import { createClient } from "npm:@supabase/supabase-js@2";

type Reminder = {
  reminder_id: string;
  booking_id: string;
  reminder_kind: "24h" | "1h";
  attempt_count: number;
  customer_name: string;
  customer_phone: string | null;
  booking_date: string;
  booking_hour: number;
  price: number | string;
};

function constantTimeEqual(left: string, right: string): boolean {
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let index = 0; index < left.length; index++) {
    difference |= left.charCodeAt(index) ^ right.charCodeAt(index);
  }
  return difference === 0;
}

function normalizeIraqiPhone(phone: string): string {
  let digits = phone.replace(/\D/g, "");
  if (digits.startsWith("00964")) digits = digits.slice(2);
  else if (digits.startsWith("00")) digits = digits.slice(2);
  if (digits.startsWith("0")) digits = `964${digits.slice(1)}`;
  else if (!digits.startsWith("964")) digits = `964${digits}`;
  if (digits.length < 10 || digits.length > 15) {
    throw new Error("customer_phone_invalid");
  }
  return digits;
}

function dateForTemplate(date: string): string {
  const [year, month, day] = date.split("-");
  if (!year || !month || !day) throw new Error("booking_date_invalid");
  return `${day}/${month}/${year}`;
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  const expectedSecret = Deno.env.get("REMINDER_CRON_SECRET") ?? "";
  const providedSecret = request.headers.get("x-cron-secret") ?? "";
  if (
    expectedSecret.length < 32 ||
    !constantTimeEqual(providedSecret, expectedSecret)
  ) {
    return jsonResponse({ error: "unauthorized" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const secretKeys = JSON.parse(
    Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}",
  ) as Record<string, string>;
  const supabaseSecret =
    secretKeys.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const whatsappToken = Deno.env.get("WHATSAPP_ACCESS_TOKEN") ?? "";
  const phoneNumberId = Deno.env.get("WHATSAPP_PHONE_NUMBER_ID") ?? "";
  const templateName = Deno.env.get("WHATSAPP_TEMPLATE_NAME") ?? "";
  const templateLanguage =
    Deno.env.get("WHATSAPP_TEMPLATE_LANGUAGE") ?? "ar";
  const graphVersion = Deno.env.get("WHATSAPP_GRAPH_API_VERSION") ?? "";

  if (
    !supabaseUrl ||
    !supabaseSecret ||
    !whatsappToken ||
    !phoneNumberId ||
    !templateName ||
    !/^v\d+\.\d+$/.test(graphVersion)
  ) {
    console.error("Reminder function is missing required configuration.");
    return jsonResponse({ error: "reminder_configuration_missing" }, 500);
  }

  const supabase = createClient(supabaseUrl, supabaseSecret, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  try {
    const { data, error } = await supabase.rpc(
      "claim_due_booking_reminders",
      { p_limit: 50 },
    );
    if (error) throw error;

    let sent = 0;
    let failed = 0;
    for (const reminder of (data ?? []) as Reminder[]) {
      try {
        if (!reminder.customer_phone) {
          throw new Error("customer_phone_missing");
        }
        const { data: booking, error: bookingError } = await supabase
          .from("bookings")
          .select("status, whatsapp_opt_in")
          .eq("id", reminder.booking_id)
          .maybeSingle();
        if (bookingError) throw bookingError;
        if (booking?.status !== "confirmed" || booking.whatsapp_opt_in !== true) {
          throw new Error("booking_no_longer_eligible");
        }

        const to = normalizeIraqiPhone(reminder.customer_phone);
        const reminderDescription = reminder.reminder_kind === "24h"
          ? "قبل 24 ساعة"
          : "قبل ساعة";
        const response = await fetch(
          `https://graph.facebook.com/${graphVersion}/${encodeURIComponent(phoneNumberId)}/messages`,
          {
            method: "POST",
            headers: {
              Authorization: `Bearer ${whatsappToken}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              messaging_product: "whatsapp",
              recipient_type: "individual",
              to,
              type: "template",
              template: {
                name: templateName,
                language: { code: templateLanguage },
                components: [
                  {
                    type: "body",
                    parameters: [
                      { type: "text", text: reminder.customer_name },
                      { type: "text", text: reminderDescription },
                      {
                        type: "text",
                        text: dateForTemplate(reminder.booking_date),
                      },
                      {
                        type: "text",
                        text: `${String(reminder.booking_hour).padStart(2, "0")}:00`,
                      },
                      { type: "text", text: `${reminder.price} د.ع` },
                    ],
                  },
                ],
              },
            }),
          },
        );

        const responseText = await response.text();
        if (!response.ok) {
          throw new Error(
            `whatsapp_api_${response.status}: ${responseText.slice(0, 400)}`,
          );
        }

        const { error: updateError } = await supabase
          .from("booking_reminders")
          .update({
            status: "sent",
            error_message: null,
            locked_at: null,
            next_attempt_at: null,
          })
          .eq("id", reminder.reminder_id);
        if (updateError) throw updateError;
        sent++;
      } catch (error) {
        const attemptCount = Number(reminder.attempt_count);
        const retryMinutes = Math.min(60, 2 ** attemptCount);
        const nextAttemptAt = attemptCount < 5
          ? new Date(Date.now() + retryMinutes * 60_000).toISOString()
          : null;
        const errorMessage = error instanceof Error
          ? error.message.slice(0, 1000)
          : "unknown_reminder_error";
        const { error: updateError } = await supabase
          .from("booking_reminders")
          .update({
            status: "failed",
            error_message: errorMessage,
            locked_at: null,
            next_attempt_at: nextAttemptAt,
          })
          .eq("id", reminder.reminder_id);
        if (updateError) {
          console.error("Could not save reminder failure:", updateError);
        }
        console.error(
          `Reminder ${reminder.reminder_id} failed on attempt ${attemptCount}.`,
          errorMessage,
        );
        failed++;
      }
    }

    return jsonResponse({ processed: sent + failed, sent, failed });
  } catch (error) {
    console.error("Could not process due reminders:", error);
    return jsonResponse({ error: "reminder_processing_failed" }, 500);
  }
});
