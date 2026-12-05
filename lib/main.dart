import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

bool supabaseConfigured = false;
const websiteUrl = 'https://alnwm161-web.github.io/aldwr/';

String toWhatsAppNumber(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('964')) return digits;
  if (digits.startsWith('0')) return '964${digits.substring(1)}';
  return '964$digits';
}

String formatHour(int hour) {
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  final period = hour < 12 ? 'صباحًا' : 'مساءً';
  return '$hour12:00 $period';
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://hctwopcpjkkldirgvetu.supabase.co',
  );
  const supabaseKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_i1M4en7B98VL8rEhbtP3jw_Iye8VC61',
  );

  if (supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
    supabaseConfigured = true;
  }

  Intl.defaultLocale = 'ar';
  runApp(const MalaabAlDawrApp());
}

class MalaabAlDawrApp extends StatelessWidget {
  const MalaabAlDawrApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ملعب البدور السباعي',
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF16A34A),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F7F5),
        fontFamily: 'Arial',
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      home: const HomePage(),
    );
  }
}

class StadiumSettings {
  final double hourlyPrice;
  final int openingHour;
  final int closingHour;
  final bool isOpen24Hours;
  final String instructions;
  final Map<String, dynamic> weeklyHours;

  const StadiumSettings({
    this.hourlyPrice = 250,
    this.openingHour = 8,
    this.closingHour = 23,
    this.isOpen24Hours = false,
    this.instructions =
        'نرجو الحضور قبل الموعد بـ 10 دقائق. يمنع التدخين داخل الملعب والحفاظ على نظافة الملعب.',
    this.weeklyHours = const {},
  });
}

class ContactPhone {
  final String id;
  final String phone;
  final String label;
  final bool isActive;

  const ContactPhone({
    required this.id,
    required this.phone,
    required this.label,
    required this.isActive,
  });
}

class Team {
  final String id;
  final String name;
  final String? phone;

  const Team({required this.id, required this.name, this.phone});
}

enum SlotStatus { available, booked, closed }

class Slot {
  final int hour;
  final SlotStatus status;
  final String? customerName;
  final String? bookingType;
  final String? bookingId;

  const Slot({
    required this.hour,
    required this.status,
    this.customerName,
    this.bookingType,
    this.bookingId,
  });
}

class BookingRecord {
  final String id;
  final DateTime date;
  final int hour;
  final String customerName;
  final String customerPhone;
  final double price;
  final String status;
  final String bookingType;
  final String? teamName;
  final String? note;

  const BookingRecord({
    required this.id,
    required this.date,
    required this.hour,
    required this.customerName,
    required this.customerPhone,
    required this.price,
    required this.status,
    required this.bookingType,
    this.teamName,
    this.note,
  });
}

class AppRepository {
  AppRepository._();
  static final AppRepository instance = AppRepository._();

  StadiumSettings settings = const StadiumSettings();
  final List<ContactPhone> phones = [
    const ContactPhone(
      id: 'phone-booking',
      phone: '07890088524',
      label: 'الحجز',
      isActive: true,
    ),
    const ContactPhone(
      id: 'phone-complaints',
      phone: '07770007426',
      label: 'الشكاوى',
      isActive: true,
    ),
  ];
  final List<Team> teams = [
    const Team(id: 'team-1', name: 'نجوم الدوري'),
    const Team(id: 'team-2', name: 'الأبطال'),
  ];
  final List<BookingRecord> bookings = [];
  final List<Map<String, dynamic>> notifications = [];
  final Set<String> closedAllDay = {};
  final Set<String> closedHours = {};

  bool get isSupabaseConfigured => supabaseConfigured;

  SupabaseClient get supabase => Supabase.instance.client;

  Future<void> loadPublicData() async {
    if (!isSupabaseConfigured) return;
    final settingsRows = await supabase
        .from('stadium_settings')
        .select()
        .eq('id', 1)
        .limit(1);
    if (settingsRows.isNotEmpty) {
      final row = settingsRows.first;
      settings = StadiumSettings(
        hourlyPrice: (row['hourly_price'] as num?)?.toDouble() ?? 250,
        openingHour: (row['opening_hour'] as num?)?.toInt() ?? 8,
        closingHour: (row['closing_hour'] as num?)?.toInt() ?? 23,
        isOpen24Hours: row['is_open_24_hours'] == true,
        instructions: (row['instructions'] as String?) ?? settings.instructions,
        weeklyHours: row['weekly_hours'] is Map
            ? Map<String, dynamic>.from(row['weekly_hours'] as Map)
            : const {},
      );
    }

    final phoneRows = await supabase
        .from('contact_phones')
        .select()
        .eq('is_active', true)
        .order('display_order');
    phones
      ..clear()
      ..addAll(
        phoneRows.map(
          (row) => ContactPhone(
            id: row['id'].toString(),
            phone: row['phone'].toString(),
            label: (row['label'] as String?) ?? 'اتصال',
            isActive: row['is_active'] == true,
          ),
        ),
      );

    final teamRows = await supabase
        .from('teams')
        .select()
        .eq('is_active', true)
        .order('name');
    teams
      ..clear()
      ..addAll(
        teamRows.map(
          (row) => Team(
            id: row['id'].toString(),
            name: row['name'].toString(),
            phone: row['phone'] as String?,
          ),
        ),
      );

    final exceptionRows = await supabase.from('schedule_exceptions').select();
    closedAllDay.clear();
    closedHours.clear();
    for (final row in exceptionRows) {
      final date = row['exception_date'] as String?;
      if (row['is_closed_all_day'] == true && date != null) {
        closedAllDay.add(date);
      } else if (date != null &&
          row['from_hour'] != null &&
          row['to_hour'] != null) {
        final from = row['from_hour'] as int;
        final to = row['to_hour'] as int;
        for (int hour = from; hour <= to; hour++) {
          closedHours.add('$date|$hour');
        }
      }
    }
  }

  String dateKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<List<Slot>> getSlots(DateTime date) async {
    if (isSupabaseConfigured) {
      final data =
          await supabase.rpc('get_day_slots', params: {'p_date': dateKey(date)})
              as List<dynamic>;
      return data.map((row) {
        final map = row as Map<String, dynamic>;
        final hour = (map['booking_hour'] as num).toInt();
        final statusText = map['status'] as String;
        return Slot(
          hour: hour,
          status: statusText == 'booked'
              ? SlotStatus.booked
              : statusText == 'closed'
              ? SlotStatus.closed
              : SlotStatus.available,
          customerName: map['customer_name'] as String?,
          bookingType: map['booking_type'] as String?,
        );
      }).toList();
    }

    final key = dateKey(date);
    final daySchedule =
        settings.weeklyHours[(date.weekday % 7).toString()] as Map? ?? {};
    final dayClosed = daySchedule['closed'] == true;
    final openingHour =
        (daySchedule['open'] as num?)?.toInt() ?? settings.openingHour;
    final closingHour =
        (daySchedule['close'] as num?)?.toInt() ?? settings.closingHour;
    final confirmed = bookings.where(
      (booking) =>
          dateKey(booking.date) == key && booking.status == 'confirmed',
    );

    return List.generate(24, (hour) {
      final outsideHours =
          !settings.isOpen24Hours &&
          (hour < openingHour || hour >= closingHour);
      final matching = confirmed.where((booking) => booking.hour == hour);
      if (closedAllDay.contains(key) ||
          dayClosed ||
          closedHours.contains('$key|$hour') ||
          outsideHours) {
        return Slot(hour: hour, status: SlotStatus.closed);
      }
      if (matching.isNotEmpty) {
        final booking = matching.first;
        return Slot(
          hour: hour,
          status: SlotStatus.booked,
          customerName: booking.customerName,
          bookingType: booking.bookingType,
          bookingId: booking.id,
        );
      }
      return Slot(hour: hour, status: SlotStatus.available);
    });
  }

  Future<String> createBooking({
    required DateTime date,
    required int hour,
    required String name,
    required String phone,
    required String note,
    String bookingType = 'individual',
    String createdVia = 'online',
    String? teamId,
    bool whatsappOptIn = false,
  }) async {
    if (isSupabaseConfigured) {
      final data = await supabase.rpc(
        'create_booking',
        params: {
          'p_booking_date': dateKey(date),
          'p_booking_hour': hour,
          'p_customer_name': name,
          'p_customer_phone': phone,
          'p_note': note,
          'p_team_id': teamId,
          'p_booking_type': bookingType,
          'p_created_via': createdVia,
          'p_whatsapp_opt_in': whatsappOptIn,
        },
      );
      if (data is List && data.isNotEmpty) {
        return data.first['id'].toString();
      }
      return data['id'].toString();
    }

    final duplicate = bookings.any(
      (booking) =>
          dateKey(booking.date) == dateKey(date) &&
          booking.hour == hour &&
          booking.status == 'confirmed',
    );
    if (duplicate) throw Exception('slot_already_booked');

    final id = 'booking-${DateTime.now().microsecondsSinceEpoch}';
    bookings.add(
      BookingRecord(
        id: id,
        date: date,
        hour: hour,
        customerName: name,
        customerPhone: phone,
        price: settings.hourlyPrice,
        status: 'confirmed',
        bookingType: bookingType,
        note: note,
      ),
    );
    notifications.insert(0, {
      'id': 'notification-${DateTime.now().microsecondsSinceEpoch}',
      'title': 'حجز جديد',
      'message':
          'حجز $name في ${date.day}/${date.month} الساعة ${formatHour(hour)}',
      'is_read': false,
      'created_at': DateTime.now().toIso8601String(),
    });
    return id;
  }

  Future<void> cancelBooking(String id) async {
    if (isSupabaseConfigured) {
      await supabase.rpc('cancel_booking', params: {'p_booking_id': id});
      return;
    }
    final index = bookings.indexWhere((booking) => booking.id == id);
    if (index >= 0) {
      final old = bookings[index];
      bookings[index] = BookingRecord(
        id: old.id,
        date: old.date,
        hour: old.hour,
        customerName: old.customerName,
        customerPhone: old.customerPhone,
        price: old.price,
        status: 'cancelled',
        bookingType: old.bookingType,
        teamName: old.teamName,
        note: old.note,
      );
    }
  }

  Future<void> updateSettings(StadiumSettings value) async {
    if (isSupabaseConfigured) {
      await supabase
          .from('stadium_settings')
          .update({
            'hourly_price': value.hourlyPrice,
            'opening_hour': value.openingHour,
            'closing_hour': value.closingHour,
            'is_open_24_hours': value.isOpen24Hours,
            'instructions': value.instructions,
            'weekly_hours': value.weeklyHours,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', 1);
    }
    settings = value;
  }

  Future<ContactPhone> savePhone(ContactPhone phone) async {
    if (!isSupabaseConfigured) return phone;

    final values = {
      'phone': phone.phone,
      'label': phone.label,
      'is_active': phone.isActive,
      'display_order': phones.indexWhere((item) => item.id == phone.id),
    };
    if (RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
    ).hasMatch(phone.id)) {
      await supabase.from('contact_phones').upsert({'id': phone.id, ...values});
      return phone;
    }

    final row = await supabase
        .from('contact_phones')
        .insert(values)
        .select('id')
        .single();
    return ContactPhone(
      id: row['id'].toString(),
      phone: phone.phone,
      label: phone.label,
      isActive: phone.isActive,
    );
  }

  Future<void> deletePhone(String id) async {
    phones.removeWhere((phone) => phone.id == id);
    if (isSupabaseConfigured) {
      await supabase.from('contact_phones').delete().eq('id', id);
    }
  }

  Future<void> addTeam(Team team) async {
    if (isSupabaseConfigured) {
      final row = await supabase
          .from('teams')
          .insert({'name': team.name, 'phone': team.phone, 'is_active': true})
          .select('id')
          .single();
      teams.add(
        Team(id: row['id'].toString(), name: team.name, phone: team.phone),
      );
      return;
    }
    teams.add(team);
  }

  Future<void> updateTeam(Team team) async {
    if (isSupabaseConfigured) {
      await supabase
          .from('teams')
          .update({
            'name': team.name,
            'phone': team.phone,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', team.id);
    }
    final index = teams.indexWhere((item) => item.id == team.id);
    if (index >= 0) teams[index] = team;
  }

  Future<void> deleteTeam(String id) async {
    if (isSupabaseConfigured) {
      await supabase.from('teams').delete().eq('id', id);
    }
    teams.removeWhere((team) => team.id == id);
  }

  Future<void> setDayClosed(DateTime date, bool closed) async {
    final key = dateKey(date);
    if (closed) {
      closedAllDay.add(key);
    } else {
      closedAllDay.remove(key);
    }
    if (isSupabaseConfigured) {
      if (closed) {
        await supabase.from('schedule_exceptions').insert({
          'exception_date': key,
          'is_closed_all_day': true,
          'reason': 'عطلة',
        });
      } else {
        await supabase
            .from('schedule_exceptions')
            .delete()
            .eq('exception_date', key)
            .eq('is_closed_all_day', true);
      }
    }
  }

  Future<void> setHoursClosed(
    DateTime date,
    int fromHour,
    int toHour,
    bool closed,
  ) async {
    final key = dateKey(date);
    for (var hour = fromHour; hour <= toHour; hour++) {
      if (closed) {
        closedHours.add('$key|$hour');
      } else {
        closedHours.remove('$key|$hour');
      }
    }

    if (!isSupabaseConfigured) return;
    if (closed) {
      await supabase.from('schedule_exceptions').insert({
        'exception_date': key,
        'from_hour': fromHour,
        'to_hour': toHour,
        'is_closed_all_day': false,
        'reason': 'إغلاق ساعات',
      });
    } else {
      await supabase
          .from('schedule_exceptions')
          .delete()
          .eq('exception_date', key)
          .eq('from_hour', fromHour)
          .eq('to_hour', toHour)
          .eq('is_closed_all_day', false);
    }
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  DateTime selectedDate = DateTime.now();
  List<Slot> slots = [];
  bool loading = true;
  String? loadError;
  int secretTapCount = 0;
  DateTime? lastSecretTap;
  final List<StreamSubscription<List<Map<String, dynamic>>>>
  _publicSubscriptions = [];
  StreamSubscription<List<Map<String, dynamic>>>? _slotSubscription;

  @override
  void initState() {
    super.initState();
    load();
    _subscribePublicData();
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      await AppRepository.instance.loadPublicData();
      final value = await AppRepository.instance.getSlots(selectedDate);
      if (!mounted) return;
      setState(() {
        slots = value;
        loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        slots = [];
        loading = false;
        loadError = AppRepository.instance.isSupabaseConfigured
            ? 'تعذر الاتصال بقاعدة البيانات. تحقق من تنفيذ المخطط وسياسات الوصول.'
            : 'تعذر تحميل البيانات.';
      });
    }
  }

  void handleTitleTap() {
    final now = DateTime.now();
    if (lastSecretTap == null ||
        now.difference(lastSecretTap!) > const Duration(milliseconds: 900)) {
      secretTapCount = 0;
    }
    lastSecretTap = now;
    secretTapCount++;
    if (secretTapCount >= 3) {
      secretTapCount = 0;
      showAdminSecretDialog();
    }
  }

  Future<void> showAdminSecretDialog() async {
    final controller = TextEditingController();
    ModalRoute<dynamic>? dialogRoute;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        dialogRoute = ModalRoute.of(dialogContext);
        return AlertDialog(
          title: const Text('دخول الإدارة'),
          content: TextField(
            controller: controller,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: 'الرمز السري'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text == '1990'),
              child: const Text('دخول'),
            ),
          ],
        );
      },
    );
    await dialogRoute?.completed;
    controller.dispose();
    if (result == true && mounted) {
      if (!AppRepository.instance.isSupabaseConfigured) {
        await _openAdmin();
        return;
      }

      final credentials = await _requestAdminCredentials();
      if (credentials == null || !mounted) return;
      try {
        final client = AppRepository.instance.supabase;
        await client.auth.signInWithPassword(
          email: credentials[0],
          password: credentials[1],
        );
        final isAdmin = await client.rpc('is_admin');
        if (isAdmin != true) {
          await client.auth.signOut();
          throw Exception('not_authorized');
        }
        await _openAdmin();
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر الدخول. تحقق من الحساب وصلاحية المسؤول.'),
          ),
        );
      }
    } else if (result == false) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('الرمز السري غير صحيح')));
    }
  }

  Future<List<String>?> _requestAdminCredentials() async {
    final emailController = TextEditingController(text: 'aldwr@gmail.com');
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    ModalRoute<dynamic>? dialogRoute;
    final credentials = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) {
        dialogRoute = ModalRoute.of(dialogContext);
        return AlertDialog(
          title: const Text('تسجيل دخول المسؤول'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) => value == null || !value.contains('@')
                      ? 'أدخل بريداً إلكترونياً صحيحاً'
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'البريد الإلكتروني',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: passwordController,
                  obscureText: true,
                  validator: (value) => value == null || value.isEmpty
                      ? 'أدخل كلمة المرور'
                      : null,
                  decoration: const InputDecoration(labelText: 'كلمة المرور'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() == true) {
                  Navigator.pop(dialogContext, [
                    emailController.text.trim(),
                    passwordController.text,
                  ]);
                }
              },
              child: const Text('دخول'),
            ),
          ],
        );
      },
    );
    await dialogRoute?.completed;
    emailController.dispose();
    passwordController.dispose();
    return credentials;
  }

  Future<void> _openAdmin() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminPage()),
    );
    if (mounted) load();
  }

  void _subscribePublicData() {
    if (!AppRepository.instance.isSupabaseConfigured) return;
    final repo = AppRepository.instance;

    var firstSettings = true;
    _publicSubscriptions.add(
      repo.supabase
          .from('stadium_settings')
          .stream(primaryKey: ['id'])
          .eq('id', 1)
          .listen((_) {
            if (firstSettings) {
              firstSettings = false;
            } else {
              load();
            }
          }, onError: (_) => _showRealtimeError()),
    );

    var firstPhones = true;
    _publicSubscriptions.add(
      repo.supabase.from('contact_phones').stream(primaryKey: ['id']).listen((
        _,
      ) {
        if (firstPhones) {
          firstPhones = false;
        } else {
          load();
        }
      }, onError: (_) => _showRealtimeError()),
    );

    var firstExceptions = true;
    _publicSubscriptions.add(
      repo.supabase
          .from('schedule_exceptions')
          .stream(primaryKey: ['id'])
          .listen((_) {
            if (firstExceptions) {
              firstExceptions = false;
            } else {
              load();
            }
          }, onError: (_) => _showRealtimeError()),
    );
    _subscribeSlotChanges();
  }

  void _subscribeSlotChanges() {
    _slotSubscription?.cancel();
    if (!AppRepository.instance.isSupabaseConfigured) return;
    var firstSnapshot = true;
    _slotSubscription = AppRepository.instance.supabase
        .from('public_slot_events')
        .stream(primaryKey: ['booking_date', 'booking_hour'])
        .eq('booking_date', AppRepository.instance.dateKey(selectedDate))
        .listen((_) {
          if (firstSnapshot) {
            firstSnapshot = false;
          } else {
            load();
          }
        }, onError: (_) => _showRealtimeError());
  }

  void _showRealtimeError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('انقطع تحديث البيانات اللحظي')),
    );
  }

  @override
  void dispose() {
    for (final subscription in _publicSubscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_slotSubscription?.cancel() ?? Future<void>.value());
    super.dispose();
  }

  Future<void> openWhatsApp(String phone) async {
    final uri = Uri.parse('https://wa.me/${toWhatsAppNumber(phone)}');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر فتح واتساب')));
    }
  }

  Future<void> callPhone(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (!await launchUrl(uri)) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر تشغيل تطبيق الاتصال')));
    }
  }

  Future<void> copyWebsiteUrl() async {
    await Clipboard.setData(const ClipboardData(text: websiteUrl));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('تم نسخ رابط الموقع')));
  }

  Future<void> shareWebsiteUrl() async {
    await SharePlus.instance.share(
      ShareParams(text: 'ملعب البدور السباعي\n$websiteUrl'),
    );
  }

  void showInstructions() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.paddingOf(context).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'تعليمات الملعب',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text(
              AppRepository.instance.settings.instructions,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 16, height: 1.8),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppRepository.instance.settings;
    final phones = AppRepository.instance.phones;
    final now = DateTime.now();
    final dates = List.generate(7, (index) {
      final date = DateTime(
        now.year,
        now.month,
        now.day,
      ).add(Duration(days: index));
      return date;
    });

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: showInstructions,
        icon: const Icon(Icons.info_outline),
        label: const Text('تعليمات الملعب'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF14532D), Color(0xFF16A34A)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 156,
                          height: 156,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: const Color(0xFFD8B45A),
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.asset(
                            'lib/file.jpg',
                            fit: BoxFit.cover,
                            semanticLabel: 'شعار ملعب البدور السباعي',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: handleTitleTap,
                        behavior: HitTestBehavior.opaque,
                        child: const Text(
                          'ملعب البدور السباعي',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'انسخ رابط الموقع أو شاركه',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsetsDirectional.only(
                          start: 12,
                          end: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: SelectableText(
                                websiteUrl,
                                maxLines: 1,
                                style: TextStyle(
                                  color: Color(0xFF14532D),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'نسخ الرابط',
                              onPressed: copyWebsiteUrl,
                              color: const Color(0xFF14532D),
                              icon: const Icon(Icons.copy),
                            ),
                            IconButton(
                              tooltip: 'مشاركة الرابط',
                              onPressed: shareWebsiteUrl,
                              color: const Color(0xFF16A34A),
                              icon: const Icon(Icons.share),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '${settings.hourlyPrice.toStringAsFixed(0)} د.ع / الساعة',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (phones.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        ...phones
                            .take(3)
                            .map(
                              (phone) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${phone.label}: ${phone.phone}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'اتصال',
                                      onPressed: () => callPhone(phone.phone),
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: const Color(
                                          0xFF14532D,
                                        ),
                                      ),
                                      icon: const Icon(Icons.phone),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      tooltip: 'واتساب',
                                      onPressed: () =>
                                          openWhatsApp(phone.phone),
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: const Color(
                                          0xFF16A34A,
                                        ),
                                      ),
                                      icon: const Icon(Icons.chat),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                      ],
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 92,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    itemCount: dates.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, index) {
                      final date = dates[index];
                      final selected = dateKey(date) == dateKey(selectedDate);
                      final label = DateFormat('EEEE', 'ar').format(date);
                      return InkWell(
                        onTap: () {
                          setState(() => selectedDate = date);
                          _subscribeSlotChanges();
                          load();
                        },
                        child: Container(
                          width: 112,
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFF16A34A)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : const Color(0xFF334155),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                DateFormat('d MMM', 'ar').format(date),
                                style: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 12)),
              if (loading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (loadError != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cloud_off_outlined,
                            size: 44,
                            color: Color(0xFFDC2626),
                          ),
                          const SizedBox(height: 12),
                          Text(loadError!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: load,
                            icon: const Icon(Icons.refresh),
                            label: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final slot = slots[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _SlotCard(
                          slot: slot,
                          date: selectedDate,
                          onBooked: load,
                        ),
                      );
                    }, childCount: slots.length),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String dateKey(DateTime date) => AppRepository.instance.dateKey(date);
}

class _SlotCard extends StatelessWidget {
  final Slot slot;
  final DateTime date;
  final VoidCallback onBooked;

  const _SlotCard({
    required this.slot,
    required this.date,
    required this.onBooked,
  });

  Future<void> openBooking(BuildContext context) async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final noteController = TextEditingController();
    final whatsappOptIn = ValueNotifier<bool>(false);
    final formKey = GlobalKey<FormState>();
    ModalRoute<dynamic>? sheetRoute;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        sheetRoute = ModalRoute.of(sheetContext);
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'حجز الساعة ${formatHour(slot.hour)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nameController,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'أدخل الاسم الكامل'
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'الاسم الكامل',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  validator: (value) => value == null || value.trim().length < 7
                      ? 'أدخل رقم هاتف صحيح'
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'رقم الهاتف',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: noteController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظة اختيارية',
                    prefixIcon: Icon(Icons.note_alt_outlined),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: whatsappOptIn,
                  builder: (context, optedIn, _) => CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: optedIn,
                    onChanged: (value) => whatsappOptIn.value = value ?? false,
                    title: const Text(
                      'أوافق على استلام تذكيرات الحجز عبر واتساب',
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    if (formKey.currentState?.validate() == true) {
                      Navigator.pop(sheetContext, true);
                    }
                  },
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('تأكيد الحجز'),
                ),
              ],
            ),
          ),
        );
      },
    );

    await sheetRoute?.completed;
    final bookingName = nameController.text.trim();
    final bookingPhone = phoneController.text.trim();
    final bookingNote = noteController.text.trim();
    final optedIn = whatsappOptIn.value;
    nameController.dispose();
    phoneController.dispose();
    noteController.dispose();
    whatsappOptIn.dispose();

    if (confirmed != true) {
      return;
    }

    try {
      await AppRepository.instance.createBooking(
        date: date,
        hour: slot.hour,
        name: bookingName,
        phone: bookingPhone,
        note: bookingNote,
        bookingType: 'individual',
        createdVia: 'online',
        whatsappOptIn: optedIn,
      );

      final settings = AppRepository.instance.settings;
      final phones = AppRepository.instance.phones;
      final message = Uri.encodeComponent(
        'ملعب البدور السباعي\n'
        'اسم الزبون: $bookingName\n'
        'رقم الهاتف: $bookingPhone\n'
        'اليوم: ${DateFormat('yyyy/MM/dd', 'ar').format(date)}\n'
        'الساعة: ${formatHour(slot.hour)}\n'
        'السعر: ${settings.hourlyPrice.toStringAsFixed(0)} د.ع',
      );

      var whatsappOpened = false;
      if (phones.isNotEmpty) {
        try {
          whatsappOpened = await launchUrl(
            Uri.parse(
              'https://wa.me/${toWhatsAppNumber(phones.first.phone)}?text=$message',
            ),
            mode: LaunchMode.externalApplication,
          );
        } catch (_) {
          whatsappOpened = false;
        }
      }

      if (context.mounted) {
        final confirmation = phones.isEmpty
            ? 'تم تأكيد الحجز، ولا يوجد رقم نشط لفتح واتساب'
            : whatsappOpened
            ? 'تم تأكيد الحجز بنجاح'
            : 'تم تأكيد الحجز، لكن تعذر فتح واتساب';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(confirmation)));
        onBooked();
      }
    } catch (error) {
      if (!context.mounted) return;
      final errorText = error is PostgrestException
          ? error.message
          : error.toString();
      final errorCode = error is PostgrestException ? error.code : null;
      debugPrint(
        'Booking failed${errorCode == null ? '' : ' ($errorCode)'}: $errorText',
      );
      final text = errorText.contains('slot_already_booked')
          ? 'تم حجز هذه الساعة من زبون آخر قبل ثوانٍ'
          : errorText.contains('day_closed') ||
                errorText.contains('slot_closed')
          ? 'الملعب مغلق في هذا اليوم أو الوقت'
          : errorText.contains('booking_outside_working_hours')
          ? 'الساعة خارج أوقات عمل الملعب'
          : errorText.contains('booking_out_of_allowed_range')
          ? 'يمكن الحجز خلال الأيام السبعة القادمة فقط'
          : errorText.contains('working_hours_not_configured')
          ? 'أوقات عمل الملعب غير مضبوطة، يرجى التواصل مع الإدارة'
          : errorText.contains('not_authorized')
          ? 'تعذر التحقق من صلاحية الحجز، يرجى التواصل مع الإدارة'
          : errorText.contains('whatsapp_phone_required')
          ? 'أدخل رقم الهاتف للموافقة على تذكيرات واتساب'
          : errorText.contains('customer_name_required')
          ? 'أدخل اسم الزبون'
          : errorCode == null
          ? 'تعذر تنفيذ الحجز. تحقق من الاتصال بالإنترنت وحاول مجدداً'
          : 'تعذر تنفيذ الحجز (رمز الخطأ: $errorCode). أرسل الرمز للمسؤول';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      onBooked();
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = slot.status == SlotStatus.available;
    final booked = slot.status == SlotStatus.booked;
    final color = available
        ? const Color(0xFF16A34A)
        : booked
        ? const Color(0xFFDC2626)
        : const Color(0xFF64748B);
    final background = available
        ? const Color(0xFFDCFCE7)
        : booked
        ? const Color(0xFFFEE2E2)
        : const Color(0xFFE2E8F0);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 90,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: Text(
              formatHour(slot.hour),
              style: TextStyle(color: color, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  available
                      ? 'متاحة للحجز'
                      : booked
                      ? 'محجوز'
                      : 'مغلق / عطلة',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                if (booked && slot.customerName != null)
                  Text(
                    slot.customerName!,
                    style: const TextStyle(color: Color(0xFF475569)),
                  ),
              ],
            ),
          ),
          if (available)
            FilledButton(
              onPressed: () => openBooking(context),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
              ),
              child: const Text('احجز الآن'),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                booked ? 'محجوز' : 'مغلق',
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }
}

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final repo = AppRepository.instance;
  bool loadingBookings = false;
  final List<StreamSubscription<List<Map<String, dynamic>>>>
  _adminSubscriptions = [];

  @override
  void initState() {
    super.initState();
    _loadBookings();
    _subscribeAdminData();
  }

  BookingRecord _bookingFromRow(Map<String, dynamic> row) => BookingRecord(
    id: row['id'].toString(),
    date: DateTime.parse(row['booking_date'].toString()),
    hour: (row['booking_hour'] as num).toInt(),
    customerName: (row['customer_name'] as String?) ?? '',
    customerPhone: (row['customer_phone'] as String?) ?? '',
    price: (row['price'] as num).toDouble(),
    status: (row['status'] as String?) ?? 'confirmed',
    bookingType: (row['booking_type'] as String?) ?? 'individual',
    teamName: row['team_name'] as String?,
    note: row['note'] as String?,
  );

  void _replaceBookings(List<Map<String, dynamic>> rows) {
    repo.bookings
      ..clear()
      ..addAll(rows.map(_bookingFromRow));
    if (mounted) setState(() {});
  }

  void _subscribeAdminData() {
    if (!repo.isSupabaseConfigured) return;
    _adminSubscriptions.add(
      repo.supabase
          .from('bookings')
          .stream(primaryKey: ['id'])
          .order('booking_date', ascending: false)
          .listen(_replaceBookings, onError: (_) => _showAdminStreamError()),
    );
    _adminSubscriptions.add(
      repo.supabase
          .from('admin_notifications')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false)
          .listen((rows) {
            repo.notifications
              ..clear()
              ..addAll(rows);
            if (mounted) setState(() {});
          }, onError: (_) => _showAdminStreamError()),
    );
  }

  void _showAdminStreamError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تعذر استقبال تحديثات الإدارة')),
    );
  }

  Future<void> _loadBookings() async {
    if (!repo.isSupabaseConfigured) return;
    setState(() => loadingBookings = true);
    try {
      final rows = await repo.supabase
          .from('bookings')
          .select()
          .order('booking_date', ascending: false)
          .order('booking_hour', ascending: false)
          .limit(500);
      _replaceBookings(
        rows.map((row) => Map<String, dynamic>.from(row)).toList(),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحميل سجل الحجوزات')),
        );
      }
    } finally {
      if (mounted) setState(() => loadingBookings = false);
    }
  }

  @override
  void dispose() {
    for (final subscription in _adminSubscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 7,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('لوحة إدارة ملعب البدور السباعي'),
          actions: [
            Stack(
              children: [
                IconButton(
                  tooltip: 'الإشعارات',
                  onPressed: _showNotifications,
                  icon: const Icon(Icons.notifications_outlined),
                ),
                if (repo.notifications.any((item) => item['is_read'] != true))
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        repo.notifications
                            .where((item) => item['is_read'] != true)
                            .length
                            .toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            IconButton(
              tooltip: 'تسجيل الخروج',
              onPressed: () async {
                if (repo.isSupabaseConfigured) {
                  await repo.supabase.auth.signOut();
                }
                if (context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.logout),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'الأرقام'),
              Tab(text: 'الإعدادات'),
              Tab(text: 'العطلات'),
              Tab(text: 'الفرق'),
              Tab(text: 'تثبيت الفرق'),
              Tab(text: 'الحجوزات'),
              Tab(text: 'الجرد'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _PhonesTab(onChanged: () => setState(() {})),
            _SettingsTab(onChanged: () => setState(() {})),
            _HolidaysTab(onChanged: () => setState(() {})),
            _TeamsTab(onChanged: () => setState(() {})),
            _RecurringTab(onCreated: _loadBookings),
            _BookingsTab(loading: loadingBookings, onRefresh: _loadBookings),
            const _ReportsTab(),
          ],
        ),
      ),
    );
  }

  Future<void> _showNotifications() async {
    if (repo.isSupabaseConfigured) {
      try {
        final rows = await repo.supabase
            .from('admin_notifications')
            .select()
            .order('created_at', ascending: false)
            .limit(100);
        repo.notifications
          ..clear()
          ..addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('تعذر تحميل الإشعارات: ${error.toString()}'),
            ),
          );
        }
      }
    }
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  'الإشعارات',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(
                child: repo.notifications.isEmpty
                    ? const Center(child: Text('لا توجد إشعارات'))
                    : ListView.builder(
                        itemCount: repo.notifications.length,
                        itemBuilder: (_, index) {
                          final item = repo.notifications[index];
                          final read = item['is_read'] == true;
                          return ListTile(
                            leading: Icon(
                              read
                                  ? Icons.notifications_none
                                  : Icons.notifications_active,
                              color: read ? Colors.grey : Colors.red,
                            ),
                            title: Text(
                              item['title']?.toString() ?? 'حجز جديد',
                            ),
                            subtitle: Text(item['message']?.toString() ?? ''),
                            onTap: () async {
                              if (!read && repo.isSupabaseConfigured) {
                                await repo.supabase
                                    .from('admin_notifications')
                                    .update({'is_read': true})
                                    .eq('id', item['id'].toString());
                              }
                              item['is_read'] = true;
                              setSheetState(() {});
                              setState(() {});
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhonesTab extends StatelessWidget {
  final VoidCallback onChanged;
  const _PhonesTab({required this.onChanged});

  Future<void> _edit(BuildContext context, [ContactPhone? old]) async {
    final phoneController = TextEditingController(text: old?.phone);
    final labelController = TextEditingController(text: old?.label);
    bool active = old?.isActive ?? true;
    ModalRoute<dynamic>? dialogRoute;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        dialogRoute = ModalRoute.of(dialogContext);
        return StatefulBuilder(
          builder: (_, setDialogState) => AlertDialog(
            title: Text(old == null ? 'إضافة رقم' : 'تعديل الرقم'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: labelController,
                  decoration: const InputDecoration(labelText: 'اسم الرقم'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إظهار للزبائن'),
                  value: active,
                  onChanged: (value) => setDialogState(() => active = value),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('حفظ'),
              ),
            ],
          ),
        );
      },
    );
    await dialogRoute?.completed;
    final phone = phoneController.text.trim();
    final label = labelController.text.trim();
    phoneController.dispose();
    labelController.dispose();
    if (saved != true) return;
    if (phone.isEmpty) return;
    final newPhone = ContactPhone(
      id: old?.id ?? 'phone-${DateTime.now().microsecondsSinceEpoch}',
      phone: phone,
      label: label.isEmpty ? 'اتصال' : label,
      isActive: active,
    );
    final repo = AppRepository.instance;
    final oldIndex = repo.phones.indexWhere((item) => item.id == newPhone.id);
    if (oldIndex >= 0) {
      repo.phones[oldIndex] = newPhone;
    } else {
      repo.phones.add(newPhone);
    }
    final savedPhone = await repo.savePhone(newPhone);
    final savedIndex = repo.phones.indexWhere((item) => item.id == newPhone.id);
    if (savedIndex >= 0) {
      repo.phones[savedIndex] = savedPhone;
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final phones = AppRepository.instance.phones;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _edit(context),
        child: const Icon(Icons.add),
      ),
      body: phones.isEmpty
          ? const Center(child: Text('لا توجد أرقام مضافة'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: phones.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, index) {
                final phone = phones[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: phone.isActive
                          ? const Color(0xFFDCFCE7)
                          : const Color(0xFFE2E8F0),
                      child: Icon(
                        Icons.phone,
                        color: phone.isActive
                            ? const Color(0xFF16A34A)
                            : Colors.grey,
                      ),
                    ),
                    title: Text(phone.phone),
                    subtitle: Text(phone.label),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: phone.isActive,
                          onChanged: (value) async {
                            final updated = ContactPhone(
                              id: phone.id,
                              phone: phone.phone,
                              label: phone.label,
                              isActive: value,
                            );
                            AppRepository.instance.phones[index] = updated;
                            await AppRepository.instance.savePhone(updated);
                            onChanged();
                          },
                        ),
                        IconButton(
                          onPressed: () => _edit(context, phone),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          onPressed: () async {
                            await AppRepository.instance.deletePhone(phone.id);
                            onChanged();
                          },
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _SettingsTab extends StatefulWidget {
  final VoidCallback onChanged;
  const _SettingsTab({required this.onChanged});

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  late TextEditingController price;
  late TextEditingController instructions;
  late int openHour;
  late int closeHour;
  late bool open24;
  late Map<String, dynamic> weeklyHours;
  static const weekdayNames = [
    'الأحد',
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
  ];

  @override
  void initState() {
    super.initState();
    final settings = AppRepository.instance.settings;
    price = TextEditingController(
      text: settings.hourlyPrice.toStringAsFixed(0),
    );
    instructions = TextEditingController(text: settings.instructions);
    openHour = settings.openingHour;
    closeHour = settings.closingHour;
    open24 = settings.isOpen24Hours;
    weeklyHours = Map<String, dynamic>.from(settings.weeklyHours);
  }

  @override
  void dispose() {
    price.dispose();
    instructions.dispose();
    super.dispose();
  }

  Map<String, dynamic> _daySchedule(int weekday) {
    final value = weeklyHours[weekday.toString()];
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  void _updateDaySchedule(int weekday, String field, Object value) {
    final schedule = _daySchedule(weekday)..[field] = value;
    weeklyHours[weekday.toString()] = schedule;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: price,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'سعر الساعة',
            suffixText: 'د.ع',
          ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          tileColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: const Text('تشغيل الملعب لمدة 24 ساعة'),
          value: open24,
          onChanged: (value) => setState(() => open24 = value),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: openHour,
                decoration: const InputDecoration(labelText: 'ساعة الفتح'),
                items: List.generate(
                  24,
                  (hour) => DropdownMenuItem(
                    value: hour,
                    child: Text(formatHour(hour)),
                  ),
                ),
                onChanged: open24
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => openHour = value);
                        }
                      },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: closeHour,
                decoration: const InputDecoration(labelText: 'ساعة الإغلاق'),
                items: List.generate(
                  24,
                  (hour) => DropdownMenuItem(
                    value: hour,
                    child: Text(formatHour(hour)),
                  ),
                ),
                onChanged: open24
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => closeHour = value);
                        }
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'جدول ساعات كل يوم (اختياري)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        ...List.generate(7, (weekday) {
          final schedule = _daySchedule(weekday);
          final isClosed = schedule['closed'] == true;
          final dayOpen =
              (schedule['open'] as num?)?.toInt() ??
              AppRepository.instance.settings.openingHour;
          final dayClose =
              (schedule['close'] as num?)?.toInt() ??
              AppRepository.instance.settings.closingHour;
          return Card(
            child: ExpansionTile(
              title: Text(weekdayNames[weekday]),
              subtitle: Text(
                isClosed
                    ? 'عطلة أسبوعية'
                    : '${formatHour(dayOpen)} - ${formatHour(dayClose)}',
              ),
              children: [
                SwitchListTile(
                  title: const Text('إغلاق هذا اليوم كل أسبوع'),
                  value: isClosed,
                  onChanged: (value) => setState(
                    () => _updateDaySchedule(weekday, 'closed', value),
                  ),
                ),
                if (!isClosed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: dayOpen,
                            decoration: const InputDecoration(
                              labelText: 'ساعة الفتح',
                            ),
                            items: List.generate(
                              24,
                              (hour) => DropdownMenuItem(
                                value: hour,
                                child: Text(formatHour(hour)),
                              ),
                            ),
                            onChanged: (value) {
                              if (value != null) {
                                setState(
                                  () => _updateDaySchedule(
                                    weekday,
                                    'open',
                                    value,
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: dayClose,
                            decoration: const InputDecoration(
                              labelText: 'ساعة الإغلاق',
                            ),
                            items: List.generate(
                              24,
                              (hour) => DropdownMenuItem(
                                value: hour,
                                child: Text(formatHour(hour)),
                              ),
                            ),
                            onChanged: (value) {
                              if (value != null) {
                                setState(
                                  () => _updateDaySchedule(
                                    weekday,
                                    'close',
                                    value,
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        }),
        const SizedBox(height: 12),
        TextField(
          controller: instructions,
          maxLines: 6,
          decoration: const InputDecoration(labelText: 'تعليمات الملعب'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () async {
            final hourlyPrice = double.tryParse(price.text);
            final opening = openHour;
            final closing = closeHour;
            if (hourlyPrice == null ||
                hourlyPrice < 0 ||
                opening < 0 ||
                opening > 23 ||
                closing < 0 ||
                closing > 23 ||
                (!open24 && opening >= closing)) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('تحقق من السعر وساعات الدوام المدخلة'),
                ),
              );
              return;
            }
            if (!open24) {
              for (var weekday = 0; weekday < 7; weekday++) {
                final schedule = _daySchedule(weekday);
                if (schedule['closed'] == true) continue;
                final dayOpen = (schedule['open'] as num?)?.toInt() ?? opening;
                final dayClose =
                    (schedule['close'] as num?)?.toInt() ?? closing;
                if (dayOpen >= dayClose) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'ساعة الإغلاق يجب أن تكون بعد الفتح في ${weekdayNames[weekday]}',
                      ),
                    ),
                  );
                  return;
                }
              }
            }

            final value = StadiumSettings(
              hourlyPrice: hourlyPrice,
              openingHour: opening,
              closingHour: closing,
              isOpen24Hours: open24,
              instructions: instructions.text,
              weeklyHours: weeklyHours,
            );
            try {
              await AppRepository.instance.updateSettings(value);
              widget.onChanged();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حفظ إعدادات الملعب')),
                );
              }
            } catch (error) {
              debugPrint('Failed to save stadium settings: $error');
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تعذر حفظ الإعدادات. تحقق من صلاحيات المسؤول والاتصال.',
                    ),
                  ),
                );
              }
            }
          },
          icon: const Icon(Icons.save_outlined),
          label: const Text('حفظ الإعدادات'),
        ),
      ],
    );
  }
}

class _HolidaysTab extends StatelessWidget {
  final VoidCallback onChanged;
  const _HolidaysTab({required this.onChanged});

  Future<void> editHours(BuildContext context, DateTime date) async {
    var fromHour = AppRepository.instance.settings.openingHour;
    var toHour = fromHour;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text('إغلاق ساعات ${DateFormat('d/M', 'ar').format(date)}'),
          content: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: fromHour,
                  decoration: const InputDecoration(labelText: 'من'),
                  items: List.generate(
                    24,
                    (hour) => DropdownMenuItem(
                      value: hour,
                      child: Text(formatHour(hour)),
                    ),
                  ),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() {
                        fromHour = value;
                        if (toHour < fromHour) toHour = fromHour;
                      });
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: toHour,
                  decoration: const InputDecoration(labelText: 'إلى'),
                  items: List.generate(
                    24,
                    (hour) => DropdownMenuItem(
                      value: hour,
                      child: Text(formatHour(hour)),
                    ),
                  ),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => toHour = value);
                  },
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إعادة فتح النطاق'),
            ),
            FilledButton(
              onPressed: toHour < fromHour
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: const Text('إغلاق النطاق'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    await AppRepository.instance.setHoursClosed(date, fromHour, toHour, result);
    onChanged();
  }

  Future<void> toggle(BuildContext context, DateTime date) async {
    final key = AppRepository.instance.dateKey(date);
    final isClosed = AppRepository.instance.closedAllDay.contains(key);
    await AppRepository.instance.setDayClosed(date, !isClosed);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final dates = List.generate(
      30,
      (index) => DateTime(
        today.year,
        today.month,
        today.day,
      ).add(Duration(days: index)),
    );
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: dates.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final date = dates[index];
        final key = AppRepository.instance.dateKey(date);
        final closed = AppRepository.instance.closedAllDay.contains(key);
        return Card(
          child: Column(
            children: [
              SwitchListTile(
                title: Text(DateFormat('EEEE d MMMM', 'ar').format(date)),
                subtitle: Text(closed ? 'اليوم عطلة مغلق' : 'اليوم مفتوح'),
                value: closed,
                onChanged: (_) => toggle(context, date),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => editHours(context, date),
                  icon: const Icon(Icons.schedule),
                  label: const Text('إغلاق أو فتح ساعات محددة'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TeamsTab extends StatelessWidget {
  final VoidCallback onChanged;
  const _TeamsTab({required this.onChanged});

  Future<void> editTeam(BuildContext context, [Team? existing]) async {
    final nameController = TextEditingController(text: existing?.name);
    final phoneController = TextEditingController(text: existing?.phone);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(existing == null ? 'إضافة فريق' : 'تعديل الفريق'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'اسم الفريق'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'رقم الهاتف'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (saved != true || nameController.text.trim().isEmpty) return;
    final team = Team(
      id: existing?.id ?? 'team-${DateTime.now().microsecondsSinceEpoch}',
      name: nameController.text.trim(),
      phone: phoneController.text.trim(),
    );
    if (existing == null) {
      await AppRepository.instance.addTeam(team);
    } else {
      await AppRepository.instance.updateTeam(team);
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final teams = AppRepository.instance.teams;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editTeam(context),
        icon: const Icon(Icons.group_add),
        label: const Text('إضافة فريق'),
      ),
      body: teams.isEmpty
          ? const Center(child: Text('لا توجد فرق'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: teams.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, index) {
                final team = teams[index];
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.groups)),
                    title: Text(team.name),
                    subtitle: Text(
                      team.phone?.isEmpty == true
                          ? 'بدون رقم'
                          : team.phone ?? '',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) async {
                        if (action == 'edit') {
                          await editTeam(context, team);
                        } else {
                          await AppRepository.instance.deleteTeam(team.id);
                          onChanged();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('تعديل')),
                        PopupMenuItem(value: 'delete', child: Text('حذف')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _RecurringTab extends StatefulWidget {
  final Future<void> Function() onCreated;
  const _RecurringTab({required this.onCreated});

  @override
  State<_RecurringTab> createState() => _RecurringTabState();
}

class _RecurringTabState extends State<_RecurringTab> {
  bool creating = false;

  Future<void> _createRule() async {
    final teams = AppRepository.instance.teams;
    if (teams.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('أضف فريقاً أولاً')));
      return;
    }

    String teamId = teams.first.id;
    int weekday = DateTime.now().weekday % 7;
    int hour = AppRepository.instance.settings.openingHour;
    DateTime startDate = DateTime.now();
    DateTime endDate = DateTime.now().add(const Duration(days: 28));
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: const Text('تثبيت أسبوعي لفريق'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: teamId,
                  decoration: const InputDecoration(labelText: 'الفريق'),
                  items: teams
                      .map(
                        (team) => DropdownMenuItem(
                          value: team.id,
                          child: Text(team.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => teamId = value);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: weekday,
                  decoration: const InputDecoration(labelText: 'يوم الأسبوع'),
                  items:
                      const [
                            'الأحد',
                            'الإثنين',
                            'الثلاثاء',
                            'الأربعاء',
                            'الخميس',
                            'الجمعة',
                            'السبت',
                          ]
                          .asMap()
                          .entries
                          .map(
                            (entry) => DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            ),
                          )
                          .toList(),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => weekday = value);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: hour,
                  decoration: const InputDecoration(labelText: 'الساعة'),
                  items: List.generate(
                    24,
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(formatHour(value)),
                    ),
                  ),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => hour = value);
                  },
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تاريخ البداية'),
                  subtitle: Text(
                    DateFormat('yyyy/MM/dd', 'ar').format(startDate),
                  ),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final value = await showDatePicker(
                      context: dialogContext,
                      initialDate: startDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      locale: const Locale('ar'),
                    );
                    if (value != null) {
                      setDialogState(() {
                        startDate = value;
                        if (endDate.isBefore(startDate)) {
                          endDate = startDate.add(const Duration(days: 28));
                        }
                      });
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تاريخ النهاية'),
                  subtitle: Text(
                    DateFormat('yyyy/MM/dd', 'ar').format(endDate),
                  ),
                  trailing: const Icon(Icons.event),
                  onTap: () async {
                    final value = await showDatePicker(
                      context: dialogContext,
                      initialDate: endDate,
                      firstDate: startDate,
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      locale: const Locale('ar'),
                    );
                    if (value != null) {
                      setDialogState(() => endDate = value);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('إنشاء الحجوزات'),
            ),
          ],
        ),
      ),
    );
    if (created != true) return;

    setState(() => creating = true);
    try {
      final client = AppRepository.instance.supabase;
      final row = await client
          .from('recurring_rules')
          .insert({
            'team_id': teamId,
            'weekday': weekday,
            'booking_hour': hour,
            'start_date': AppRepository.instance.dateKey(startDate),
            'end_date': AppRepository.instance.dateKey(endDate),
            'is_active': true,
          })
          .select('id')
          .single();
      final count = await client.rpc(
        'generate_recurring_bookings',
        params: {'p_rule_id': row['id'].toString()},
      );
      await widget.onCreated();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تم إنشاء $count حجز أسبوعي')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر إنشاء التثبيت؛ تحقق من صلاحيات المسؤول والمخطط',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AppRepository.instance.isSupabaseConfigured) {
      return const Center(child: Text('التثبيت الدوري يتطلب اتصال Supabase'));
    }

    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Text(
            'حجز الفريق في اليوم والساعة نفسها أسبوعياً حتى تاريخ النهاية.',
            textAlign: TextAlign.center,
          ),
        ),
        FilledButton.icon(
          onPressed: creating ? null : _createRule,
          icon: creating
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add),
          label: const Text('إضافة تثبيت أسبوعي'),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: AppRepository.instance.supabase
                .from('recurring_rules')
                .stream(primaryKey: ['id'])
                .order('start_date', ascending: false),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('تعذر تحميل التثبيتات الدورية'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rules = snapshot.data!
                  .where((rule) => rule['is_active'] == true)
                  .toList();
              if (rules.isEmpty) {
                return const Center(child: Text('لا توجد تثبيتات فعّالة'));
              }
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: rules.length,
                itemBuilder: (_, index) {
                  final rule = rules[index];
                  final matchingTeams = AppRepository.instance.teams
                      .where((item) => item.id == rule['team_id'])
                      .toList();
                  final team = matchingTeams.isEmpty
                      ? null
                      : matchingTeams.first;
                  final weekday = (rule['weekday'] as num).toInt();
                  final hour = (rule['booking_hour'] as num).toInt();
                  final weekdayNames = [
                    'الأحد',
                    'الإثنين',
                    'الثلاثاء',
                    'الأربعاء',
                    'الخميس',
                    'الجمعة',
                    'السبت',
                  ];
                  return Card(
                    child: ListTile(
                      title: Text(team?.name ?? 'فريق'),
                      subtitle: Text(
                        '${weekdayNames[weekday]} ${formatHour(hour)}'
                        ' — ${rule['start_date']} إلى ${rule['end_date']}',
                      ),
                      trailing: IconButton(
                        tooltip: 'إلغاء التثبيت والحجوزات القادمة',
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        onPressed: () async {
                          try {
                            final count = await AppRepository.instance.supabase
                                .rpc(
                                  'cancel_recurring_rule',
                                  params: {'p_rule_id': rule['id'].toString()},
                                );
                            await widget.onCreated();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'أُلغي التثبيت و $count حجز قادم',
                                  ),
                                ),
                              );
                            }
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تعذر إلغاء التثبيت'),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BookingsTab extends StatefulWidget {
  final bool loading;
  final Future<void> Function() onRefresh;
  const _BookingsTab({required this.loading, required this.onRefresh});

  @override
  State<_BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<_BookingsTab> {
  String searchText = '';

  Future<void> _addManualBooking() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final note = TextEditingController();
    final formKey = GlobalKey<FormState>();
    ModalRoute<dynamic>? dialogRoute;
    var date = DateTime.now();
    var hour = AppRepository.instance.settings.openingHour;
    var whatsappOptIn = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        dialogRoute = ModalRoute.of(dialogContext);
        return StatefulBuilder(
          builder: (_, setDialogState) => AlertDialog(
            title: const Text('إضافة حجز يدوي'),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: name,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'أدخل اسم الزبون'
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'اسم الزبون',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      validator: (value) =>
                          whatsappOptIn &&
                              (value == null || value.trim().length < 7)
                          ? 'أدخل رقم هاتف صحيحاً لإرسال التذكيرات'
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'رقم الهاتف',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: note,
                      decoration: const InputDecoration(labelText: 'ملاحظة'),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('تاريخ الحجز'),
                      subtitle: Text(
                        DateFormat('yyyy/MM/dd', 'ar').format(date),
                      ),
                      trailing: const Icon(Icons.calendar_month),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate: date,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                          locale: const Locale('ar'),
                        );
                        if (picked != null) {
                          setDialogState(() => date = picked);
                        }
                      },
                    ),
                    DropdownButtonFormField<int>(
                      initialValue: hour,
                      decoration: const InputDecoration(labelText: 'الساعة'),
                      items: List.generate(
                        24,
                        (value) => DropdownMenuItem(
                          value: value,
                          child: Text(formatHour(value)),
                        ),
                      ),
                      onChanged: (value) {
                        if (value != null) setDialogState(() => hour = value);
                      },
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: whatsappOptIn,
                      onChanged: (value) =>
                          setDialogState(() => whatsappOptIn = value ?? false),
                      title: const Text(
                        'أكد الزبون موافقته على تذكيرات واتساب',
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  if (formKey.currentState?.validate() == true) {
                    Navigator.pop(dialogContext, true);
                  }
                },
                child: const Text('حفظ الحجز'),
              ),
            ],
          ),
        );
      },
    );
    await dialogRoute?.completed;
    final bookingName = name.text.trim();
    final bookingPhone = phone.text.trim();
    final bookingNote = note.text.trim();
    name.dispose();
    phone.dispose();
    note.dispose();

    if (confirmed == true) {
      try {
        await AppRepository.instance.createBooking(
          date: date,
          hour: hour,
          name: bookingName,
          phone: bookingPhone,
          note: bookingNote,
          bookingType: 'manual',
          createdVia: 'manual',
          whatsappOptIn: whatsappOptIn,
        );
        await widget.onRefresh();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تمت إضافة الحجز اليدوي')),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تعذر الحجز؛ تحقق من التوفر وصلاحية المسؤول'),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookings = AppRepository.instance.bookings;
    if (widget.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final query = searchText.trim().toLowerCase();
    final filtered = bookings.where((booking) {
      if (query.isEmpty) return true;
      final values = [
        booking.customerName,
        booking.customerPhone,
        booking.teamName ?? '',
        DateFormat('yyyy-MM-dd', 'ar').format(booking.date),
      ];
      return values.any((value) => value.toLowerCase().contains(query));
    }).toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addManualBooking,
        icon: const Icon(Icons.add),
        label: const Text('حجز يدوي'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              onChanged: (value) => setState(() => searchText = value),
              decoration: const InputDecoration(
                labelText: 'بحث بالاسم أو الهاتف أو الفريق أو التاريخ',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: widget.onRefresh,
              child: filtered.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 150),
                        Center(
                          child: Text(
                            bookings.isEmpty
                                ? 'لا توجد حجوزات مسجلة'
                                : 'لا توجد نتائج مطابقة',
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final booking = filtered[index];
                        final typeLabel = booking.bookingType == 'team'
                            ? 'حجز فريق ثابت'
                            : booking.bookingType == 'manual'
                            ? 'حجز يدوي / واتساب'
                            : 'حجز أونلاين';
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  booking.customerName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${DateFormat('yyyy/MM/dd', 'ar').format(booking.date)}  ${formatHour(booking.hour)}',
                                ),
                                Text(
                                  'الهاتف: ${booking.customerPhone}  •  المبلغ: ${booking.price.toStringAsFixed(0)} د.ع',
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  typeLabel,
                                  style: const TextStyle(
                                    color: Color(0xFF166534),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (booking.status == 'cancelled')
                                  const Text(
                                    'ملغى',
                                    style: TextStyle(
                                      color: Colors.red,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () async {
                                          await Clipboard.setData(
                                            ClipboardData(
                                              text: booking.customerPhone,
                                            ),
                                          );
                                          if (context.mounted)
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'تم نسخ رقم الهاتف',
                                                ),
                                              ),
                                            );
                                        },
                                        icon: const Icon(Icons.copy),
                                        label: const Text('نسخ الرقم'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () async {
                                          final details =
                                              'ملعب البدور السباعي\n'
                                              'الاسم: ${booking.customerName}\n'
                                              'الهاتف: ${booking.customerPhone}\n'
                                              'التاريخ: ${DateFormat('yyyy/MM/dd', 'ar').format(booking.date)}\n'
                                              'الساعة: ${formatHour(booking.hour)}\n'
                                              'المبلغ: ${booking.price.toStringAsFixed(0)} د.ع';
                                          await Clipboard.setData(
                                            ClipboardData(text: details),
                                          );
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'تم نسخ تفاصيل الحجز',
                                                ),
                                              ),
                                            );
                                          }
                                        },
                                        icon: const Icon(
                                          Icons.description_outlined,
                                        ),
                                        label: const Text('نسخ التفاصيل'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (booking.status == 'confirmed')
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: () async {
                                            try {
                                              await AppRepository.instance
                                                  .cancelBooking(booking.id);
                                              await widget.onRefresh();
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'تم إلغاء الحجز وإتاحة الساعة',
                                                    ),
                                                  ),
                                                );
                                              }
                                            } catch (_) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'تعذر الإلغاء؛ تأكد من صلاحية المسؤول',
                                                    ),
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          style: FilledButton.styleFrom(
                                            backgroundColor: Colors.red,
                                          ),
                                          icon: const Icon(
                                            Icons.cancel_outlined,
                                          ),
                                          label: const Text('إلغاء الحجز'),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportsTab extends StatefulWidget {
  const _ReportsTab();

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  String period = 'daily';

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final start = period == 'daily'
        ? DateTime(today.year, today.month, today.day)
        : period == 'weekly'
        ? DateTime(
            today.year,
            today.month,
            today.day,
          ).subtract(Duration(days: today.weekday - 1))
        : DateTime(today.year, today.month, 1);
    final end = period == 'daily'
        ? start.add(const Duration(days: 1))
        : period == 'weekly'
        ? start.add(const Duration(days: 7))
        : DateTime(start.year, start.month + 1, 1);
    final bookings = AppRepository.instance.bookings
        .where(
          (booking) =>
              !booking.date.isBefore(start) && booking.date.isBefore(end),
        )
        .toList();
    final confirmed = bookings
        .where((booking) => booking.status == 'confirmed')
        .toList();
    final cancelled = bookings
        .where((booking) => booking.status == 'cancelled')
        .toList();
    final revenue = confirmed.fold<double>(
      0,
      (sum, booking) => sum + booking.price,
    );
    final upcoming = confirmed
        .where(
          (booking) => !DateTime(
            booking.date.year,
            booking.date.month,
            booking.date.day,
          ).isBefore(DateTime(today.year, today.month, today.day)),
        )
        .length;

    final cards = [
      ('الحجوزات المؤكدة', confirmed.length.toString(), Icons.check_circle),
      ('الحجوزات الملغاة', cancelled.length.toString(), Icons.cancel),
      ('القادمة', upcoming.toString(), Icons.upcoming),
      ('الإيراد المؤكد', '${revenue.toStringAsFixed(0)} د.ع', Icons.payments),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          initialValue: period,
          decoration: const InputDecoration(labelText: 'الفترة'),
          items: const [
            DropdownMenuItem(value: 'daily', child: Text('يومي')),
            DropdownMenuItem(value: 'weekly', child: Text('أسبوعي')),
            DropdownMenuItem(value: 'monthly', child: Text('شهري')),
          ],
          onChanged: (value) {
            if (value != null) setState(() => period = value);
          },
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.25,
          ),
          itemCount: cards.length,
          itemBuilder: (_, index) {
            final card = cards[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(card.$3, color: const Color(0xFF16A34A), size: 30),
                    const SizedBox(height: 8),
                    Text(
                      card.$2,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(card.$1, textAlign: TextAlign.center),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        const Text(
          'تفاصيل الحجوزات المؤكدة',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        ...confirmed.map(
          (booking) => Card(
            child: ListTile(
              title: Text(booking.customerName),
              subtitle: Text(
                '${DateFormat('yyyy/MM/dd', 'ar').format(booking.date)} ${formatHour(booking.hour)}',
              ),
              trailing: Text('${booking.price.toStringAsFixed(0)} د.ع'),
            ),
          ),
        ),
      ],
    );
  }
}
