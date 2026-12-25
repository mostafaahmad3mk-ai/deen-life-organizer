import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
  await NotificationService.init();
  runApp(const DeenLifeApp());
}

class SystemService {
  static const _ch = MethodChannel('deen_system');
  static Future<void> startLock() async { try { await _ch.invokeMethod('startLock'); } catch (_) {} }
  static Future<void> stopLock() async { try { await _ch.invokeMethod('stopLock'); } catch (_) {} }
  static Future<Map<String, bool>> status() async {
    try {
      final res = await _ch.invokeMethod('getPermissionStatus');
      return Map<String, bool>.from(res);
    } catch (_) { return {}; }
  }
  static Future<void> open(String type) async {
    try { await _ch.invokeMethod('openSettings', {'type': type}); } catch (_) {}
  }
  static Future<void> requestRuntime(List<String> perms) async {
    try { await _ch.invokeMethod('requestRuntime', {'perms': perms}); } catch (_) {}
  }
}

class DeenLifeApp extends StatefulWidget {
  const DeenLifeApp({super.key});
  static _DeenLifeAppState? of(BuildContext c) => c.findAncestorStateOfType<_DeenLifeAppState>();
  @override
  State<DeenLifeApp> createState() => _DeenLifeAppState();
}

class _DeenLifeAppState extends State<DeenLifeApp> {
  Color globalBg = const Color(0xFF000000);
  Color globalText = const Color(0xFFFFFFFF);
  final Map<SectionType, Color> secBg = {for (final s in SectionType.values) s: const Color(0xFF000000)};
  final Map<SectionType, Color> secText = {for (final s in SectionType.values) s: const Color(0xFFFFFFFF)};
  final Map<SectionType, Color> secAcc = {
    SectionType.prayer: const Color(0xFF10B981),
    SectionType.study: const Color(0xFF3B82F6),
    SectionType.health: const Color(0xFFF59E0B),
    SectionType.custom: const Color(0xFFD4AF37),
  };

  @override
  void initState() { super.initState(); _loadColors(); }

  Future<void> _loadColors() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('colors_v4');
    if (raw != null && raw.isNotEmpty) {
      final m = Map<String, dynamic>.from(jsonDecode(raw));
      setState(() {
        globalBg = Color(m['gbg'] ?? 0xFF000000);
        globalText = Color(m['gtxt'] ?? 0xFFFFFFFF);
        for (final s in SectionType.values) {
          secBg[s] = Color(m['bg_${s.name}'] ?? 0xFF000000);
          secText[s] = Color(m['tx_${s.name}'] ?? 0xFFFFFFFF);
          secAcc[s] = Color(m['ac_${s.name}'] ?? secAcc[s]!.value);
        }
      });
    }
  }

  Future<void> _saveColors() async {
    final p = await SharedPreferences.getInstance();
    final m = <String, int>{
      'gbg': globalBg.value,
      'gtxt': globalText.value,
      for (final s in SectionType.values) 'bg_${s.name}': secBg[s]!.value,
      for (final s in SectionType.values) 'tx_${s.name}': secText[s]!.value,
      for (final s in SectionType.values) 'ac_${s.name}': secAcc[s]!.value,
    };
    await p.setString('colors_v4', jsonEncode(m));
  }

  void updateColors(VoidCallback fn) { setState(fn); _saveColors(); }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'رفيق اليوم',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: globalBg,
        colorScheme: ColorScheme.dark(
          primary: globalText,
          secondary: secAcc[SectionType.custom]!,
          surface: globalBg,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: globalBg,
          foregroundColor: globalText,
          elevation: 0,
          centerTitle: true,
        ),
      ),
      builder: (c, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const HomeScreen(),
    );
  }
}

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: android));
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestExactAlarmsPermission();
  }

  static Future<void> cancelAll() async => await _plugin.cancelAll();

  static Future<void> showNow({required int id, required String title, required String body}) async {
    const det = AndroidNotificationDetails(
      'deen_now_v5',
      'تنبيهات فورية',
      channelDescription: 'تنبيهات المنبه والتركيز والامتحانات',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
    );
    await _plugin.show(id, title, body, const NotificationDetails(android: det));
  }

  static Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    var sch = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (sch.isBefore(now)) sch = sch.add(const Duration(days: 1));
    const det = AndroidNotificationDetails(
      'deen_sched_v7',
      'منبهات المهام الإجبارية',
      channelDescription: 'منبهات الصلاة وجدول المذاكرة والأكل والشرب',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
    );
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      sch,
      const NotificationDetails(android: det),
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> scheduleOneOff({
    required int id,
    required String title,
    required String body,
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
  }) async {
    final sch = tz.TZDateTime(tz.local, year, month, day, hour, minute);
    if (sch.isBefore(tz.TZDateTime.now(tz.local))) return;
    const det = AndroidNotificationDetails(
      'deen_exam_v2',
      'منبهات الامتحانات',
      channelDescription: 'تنبيهات مواعيد الامتحانات الرسمية',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
    );
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      sch,
      const NotificationDetails(android: det),
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }
}

enum SectionType { prayer, study, health, custom }

extension SectionInfo on SectionType {
  String get label => switch (this) {
        SectionType.prayer => 'الصلوات',
        SectionType.study => 'المذاكرة',
        SectionType.health => 'الأكل والشرب',
        SectionType.custom => 'بطاقاتي الخاصة',
      };
  IconData get icon => switch (this) {
        SectionType.prayer => Icons.mosque_rounded,
        SectionType.study => Icons.menu_book_rounded,
        SectionType.health => Icons.water_drop_rounded,
        SectionType.custom => Icons.auto_awesome_rounded,
      };
}

class LifeTask {
  final String id;
  final String title;
  int sh, sm, eh, em;
  final SectionType section;
  bool done;
  LifeTask({
    required this.id,
    required this.title,
    required this.sh,
    required this.sm,
    required this.eh,
    required this.em,
    required this.section,
    this.done = false,
  });
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'sh': sh,
        'sm': sm,
        'eh': eh,
        'em': em,
        'section': section.name,
        'done': done,
      };
  factory LifeTask.fromJson(Map<String, dynamic> j) => LifeTask(
        id: j['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
        title: j['title'] ?? '',
        sh: j['sh'] ?? 8,
        sm: j['sm'] ?? 0,
        eh: j['eh'] ?? 9,
        em: j['em'] ?? 0,
        section: SectionType.values.firstWhere(
          (e) => e.name == (j['section'] ?? 'custom'),
          orElse: () => SectionType.custom,
        ),
        done: j['done'] ?? false,
      );
}

class StudyDayItem {
  final int day;
  final String title;
  int sh, sm, eh, em;
  bool done;
  StudyDayItem({
    required this.day,
    required this.title,
    this.sh = 16,
    this.sm = 0,
    this.eh = 18,
    this.em = 0,
    this.done = false,
  });
  Map<String, dynamic> toJson() => {
        'day': day,
        'title': title,
        'sh': sh,
        'sm': sm,
        'eh': eh,
        'em': em,
        'done': done,
      };
  factory StudyDayItem.fromJson(Map<String, dynamic> j) => StudyDayItem(
        day: j['day'] ?? 1,
        title: j['title'] ?? '',
        sh: j['sh'] ?? 16,
        sm: j['sm'] ?? 0,
        eh: j['eh'] ?? 18,
        em: j['em'] ?? 0,
        done: j['done'] ?? false,
      );
}

class ExamItem {
  final String subject;
  final String dateLabel;
  final int year, month, day;
  final int sh, sm, eh, em;
  final bool isLeave;
  final bool isLanguage;
  ExamItem({
    required this.subject,
    required this.dateLabel,
    required this.year,
    required this.month,
    required this.day,
    required this.sh,
    required this.sm,
    required this.eh,
    required this.em,
    this.isLeave = false,
    this.isLanguage = false,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = 0;
  int _studySubTab = 0;
  SectionType? _filter;
  Timer? _timer;
  String? _shownId;

  final List<LifeTask> _fixed = [
    LifeTask(id: 'p1', title: 'صلاة الفجر', sh: 5, sm: 0, eh: 5, em: 20, section: SectionType.prayer),
    LifeTask(id: 'p2', title: 'صلاة الظهر', sh: 12, sm: 30, eh: 12, em: 50, section: SectionType.prayer),
    LifeTask(id: 'p3', title: 'صلاة العصر', sh: 15, sm: 45, eh: 16, em: 5, section: SectionType.prayer),
    LifeTask(id: 'p4', title: 'صلاة المغرب', sh: 18, sm: 15, eh: 18, em: 35, section: SectionType.prayer),
    LifeTask(id: 'p5', title: 'صلاة العشاء', sh: 19, sm: 45, eh: 20, em: 5, section: SectionType.prayer),
    LifeTask(id: 'h1', title: 'فطار صحي + كوب ماء', sh: 9, sm: 0, eh: 9, em: 30, section: SectionType.health),
    LifeTask(id: 'h2', title: 'شرب ماء (كوبين)', sh: 14, sm: 0, eh: 14, em: 15, section: SectionType.health),
    LifeTask(id: 'h3', title: 'عشاء خفيف + راحة', sh: 20, sm: 15, eh: 20, em: 45, section: SectionType.health),
  ];

  List<LifeTask> _custom = [];

  final List<StudyDayItem> _studyDays = [
    StudyDayItem(day: 1, title: 'Day 1: Unit (1) Science 🧪'),
    StudyDayItem(day: 2, title: 'Day 2: Unit (1,2) Math 🔢'),
    StudyDayItem(day: 3, title: 'Day 3: الوحدة (1,3) دراسات 🌍'),
    StudyDayItem(day: 4, title: 'Day 4: نحو كله + التعبير + كل نصوص الاستماع'),
    StudyDayItem(day: 5, title: 'Day 5: Unit (2) Science 🧪'),
    StudyDayItem(day: 6, title: 'Day 6: Unit (1,2,3,4) English 📗'),
    StudyDayItem(day: 7, title: 'Day 7: Unit (3,4) Math 🔢'),
    StudyDayItem(day: 8, title: 'Day 8: الوحدة (2,4) دراسات 🌍'),
    StudyDayItem(day: 9, title: 'Day 9: كل النصوص والقراءة 📗'),
    StudyDayItem(day: 10, title: 'Day 10: Unit (3) Science 🧪'),
    StudyDayItem(day: 11, title: 'Day 11: Unit (5,6,story) English 📗'),
    StudyDayItem(day: 12, title: 'Day 12: Unit (4) Science 🧪'),
    StudyDayItem(day: 13, title: 'Day 13: New Close Up 📗 + Deutsch 📗'),
    StudyDayItem(day: 14, title: 'Day 14: دين ☪️ + ICT 💻'),
  ];

  final List<ExamItem> _exams = const [
    ExamItem(subject: 'اللغة الأجنبية الأولى (مستوى رفيع)', dateLabel: 'الأحد 3 / 1 / 2027', year: 2027, month: 1, day: 3, sh: 9, sm: 0, eh: 11, em: 0, isLanguage: true),
    ExamItem(subject: 'اللغة الأجنبية الثانية (مستوى رفيع)', dateLabel: 'الاثنين 4 / 1 / 2027', year: 2027, month: 1, day: 4, sh: 9, sm: 0, eh: 10, em: 30, isLanguage: true),
    ExamItem(subject: 'التربية الدينية', dateLabel: 'الخميس 14 / 1 / 2027', year: 2027, month: 1, day: 14, sh: 9, sm: 0, eh: 10, em: 30),
    ExamItem(subject: 'التربية الفنية', dateLabel: 'الخميس 14 / 1 / 2027', year: 2027, month: 1, day: 14, sh: 11, sm: 0, eh: 13, em: 0),
    ExamItem(subject: 'اللغة العربية والخط والإملاء', dateLabel: 'السبت 16 / 1 / 2027', year: 2027, month: 1, day: 16, sh: 9, sm: 0, eh: 11, em: 30),
    ExamItem(subject: 'الدراسات الاجتماعية', dateLabel: 'الأحد 17 / 1 / 2027', year: 2027, month: 1, day: 17, sh: 9, sm: 0, eh: 11, em: 0),
    ExamItem(subject: 'اللغة الأجنبية', dateLabel: 'الاثنين 18 / 1 / 2027', year: 2027, month: 1, day: 18, sh: 9, sm: 0, eh: 11, em: 0),
    ExamItem(subject: 'إجازة عيد الغطاس (لا امتحانات)', dateLabel: 'الثلاثاء 19 / 1 / 2027', year: 2027, month: 1, day: 19, sh: 0, sm: 0, eh: 0, em: 0, isLeave: true),
    ExamItem(subject: 'الرياضيات', dateLabel: 'الأربعاء 20 / 1 / 2027', year: 2027, month: 1, day: 20, sh: 9, sm: 0, eh: 11, em: 0),
    ExamItem(subject: 'الكمبيوتر وتكنولوجيا المعلومات', dateLabel: 'الأربعاء 20 / 1 / 2027', year: 2027, month: 1, day: 20, sh: 11, sm: 30, eh: 12, em: 30),
    ExamItem(subject: 'العلوم', dateLabel: 'الخميس 21 / 1 / 2027', year: 2027, month: 1, day: 21, sh: 9, sm: 0, eh: 11, em: 0),
  ];

  List<LifeTask> get _all => [..._fixed, ..._custom];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAll();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _checkAlarm());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAlarm();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final p = await SharedPreferences.getInstance();
    for (final t in _fixed) { t.done = p.getBool('done_${t.id}') ?? false; }
    final raw = p.getString('custom_v4');
    if (raw != null && raw.isNotEmpty) {
      _custom = (jsonDecode(raw) as List)
          .map((e) => LifeTask.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    final rawStudy = p.getString('study_days_v2');
    if (rawStudy != null && rawStudy.isNotEmpty) {
      final list = (jsonDecode(rawStudy) as List)
          .map((e) => StudyDayItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      for (var i = 0; i < _studyDays.length && i < list.length; i++) {
        _studyDays[i].done = list[i].done;
        _studyDays[i].sh = list[i].sh;
        _studyDays[i].sm = list[i].sm;
        _studyDays[i].eh = list[i].eh;
        _studyDays[i].em = list[i].em;
      }
    }
    if (mounted) setState(() {});
    _scheduleAll();
    _checkAlarm();
  }

  void _checkAlarm() {
    if (!mounted) return;
    final now = DateTime.now();
    final nowM = now.hour * 60 + now.minute;

    for (final t in _all) {
      if (t.done) continue;
      final st = t.sh * 60 + t.sm;
      if (nowM >= st && nowM <= st + 1 && _shownId != 't_${t.id}') {
        _shownId = 't_${t.id}';
        _openBlocker(t.title, '${_fmt(t.sh, t.sm)} ← ${_fmt(t.eh, t.em)}', 't_${t.id}');
        return;
      }
    }

    for (final s in _studyDays) {
      if (s.done) continue;
      final st = s.sh * 60 + s.sm;
      if (nowM >= st && nowM <= st + 1 && _shownId != 's_${s.day}') {
        _shownId = 's_${s.day}';
        _openBlocker(s.title, '${_fmt(s.sh, s.sm)} ← ${_fmt(s.eh, s.em)}', 's_${s.day}');
        return;
      }
    }

    for (var i = 0; i < _exams.length; i++) {
      final ex = _exams[i];
      if (ex.isLeave) continue;
      if (now.year == ex.year && now.month == ex.month && now.day == ex.day) {
        final st = ex.sh * 60 + ex.sm;
        if (nowM >= st && nowM <= st + 1 && _shownId != 'e_$i') {
          _shownId = 'e_$i';
          _openBlocker('امتحان: ${ex.subject}', '${ex.dateLabel} • ${_fmt(ex.sh, ex.sm)}', 'e_$i');
          return;
        }
      }
    }
  }

  void _openBlocker(String title, String subtitle, String key) {
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BlockingAlarmScreen(title: title, subtitle: subtitle),
      ),
    ).then((_) => _shownId = null);
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    for (final t in _fixed) { await p.setBool('done_${t.id}', t.done); }
    await p.setString('custom_v4', jsonEncode(_custom.map((e) => e.toJson()).toList()));
    await p.setString('study_days_v2', jsonEncode(_studyDays.map((e) => e.toJson()).toList()));
  }

  Future<void> _scheduleAll() async {
    await NotificationService.cancelAll();
    int idCounter = 100;
    for (final t in _all) {
      await NotificationService.scheduleDaily(
        id: idCounter++,
        title: 'بداية: ${t.title}',
        body: 'من ${_fmt(t.sh, t.sm)} إلى ${_fmt(t.eh, t.em)}',
        hour: t.sh,
        minute: t.sm,
      );
      await NotificationService.scheduleDaily(
        id: idCounter++,
        title: 'نهاية: ${t.title}',
        body: 'انتهى وقت ${t.title}',
        hour: t.eh,
        minute: t.em,
      );
    }
    for (final s in _studyDays) {
      await NotificationService.scheduleDaily(
        id: idCounter++,
        title: 'مذاكرة ${s.title}',
        body: 'ابدأ الجدول من ${_fmt(s.sh, s.sm)} لـ ${_fmt(s.eh, s.em)}',
        hour: s.sh,
        minute: s.sm,
      );
      await NotificationService.scheduleDaily(
        id: idCounter++,
        title: 'نهاية جلسة ${s.title}',
        body: 'خلصت الجلسة',
        hour: s.eh,
        minute: s.em,
      );
    }
    for (final ex in _exams) {
      if (ex.isLeave) continue;
      await NotificationService.scheduleOneOff(
        id: idCounter++,
        title: 'امتحان: ${ex.subject}',
        body: '${ex.dateLabel} من ${_fmt(ex.sh, ex.sm)} إلى ${_fmt(ex.eh, ex.em)}',
        year: ex.year,
        month: ex.month,
        day: ex.day,
        hour: ex.sh,
        minute: ex.sm,
      );
    }
  }

  String _fmt(int h, int m) =>
      '${h % 12 == 0 ? 12 : h % 12}:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'م' : 'ص'}';

  Future<void> _editTime({
    required String title,
    required int sh,
    required int sm,
    required int eh,
    required int em,
    required Function(int, int, int, int) onSave,
  }) async {
    TimeOfDay st = TimeOfDay(hour: sh, minute: sm);
    TimeOfDay en = TimeOfDay(hour: eh, minute: em);
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('تعديل وقت: $title',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('من: ${_fmt(st.hour, st.minute)}', style: const TextStyle(color: Colors.white)),
                  OutlinedButton(
                    onPressed: () async {
                      final p = await showTimePicker(context: ctx, initialTime: st);
                      if (p != null) {
                        setM(() {
                          st = p;
                          en = TimeOfDay(hour: (p.hour + 1) % 24, minute: p.minute);
                        });
                      }
                    },
                    child: const Text('البداية'),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('إلى: ${_fmt(en.hour, en.minute)}', style: const TextStyle(color: Colors.white)),
                  OutlinedButton(
                    onPressed: () async {
                      final p = await showTimePicker(context: ctx, initialTime: en);
                      if (p != null) setM(() => en = p);
                    },
                    child: const Text('النهاية'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                  onPressed: () async {
                    onSave(st.hour, st.minute, en.hour, en.minute);
                    await _save();
                    await _scheduleAll();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addTask({SectionType defaultSec = SectionType.custom}) async {
    final ctrl = TextEditingController();
    SectionType sec = defaultSec;
    TimeOfDay st = const TimeOfDay(hour: 12, minute: 0);
    TimeOfDay en = const TimeOfDay(hour: 13, minute: 0);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('إضافة مهمة (المنبه إجباري)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.white)),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'عنوان المهمة',
                  labelStyle: const TextStyle(color: Colors.white70),
                  filled: true,
                  fillColor: const Color(0xFF1E1E1E),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: SectionType.values.map((s) => ChoiceChip(
                  label: Text(s.label),
                  selected: sec == s,
                  selectedColor: Colors.white24,
                  labelStyle: TextStyle(color: sec == s ? Colors.white : Colors.white70),
                  onSelected: (_) => setM(() => sec = s),
                )).toList(),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('من: ${_fmt(st.hour, st.minute)}', style: const TextStyle(color: Colors.white)),
                  OutlinedButton(
                    onPressed: () async {
                      final p = await showTimePicker(context: ctx, initialTime: st);
                      if (p != null) {
                        setM(() {
                          st = p;
                          en = TimeOfDay(hour: (p.hour + 1) % 24, minute: p.minute);
                        });
                      }
                    },
                    child: const Text('البداية'),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('إلى: ${_fmt(en.hour, en.minute)}', style: const TextStyle(color: Colors.white)),
                  OutlinedButton(
                    onPressed: () async {
                      final p = await showTimePicker(context: ctx, initialTime: en);
                      if (p != null) setM(() => en = p);
                    },
                    child: const Text('النهاية'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    final title = ctrl.text.trim();
                    if (title.isEmpty) return;
                    setState(() {
                      _custom.add(LifeTask(
                        id: 'c_${DateTime.now().millisecondsSinceEpoch}',
                        title: title,
                        sh: st.hour,
                        sm: st.minute,
                        eh: en.hour,
                        em: en.minute,
                        section: sec,
                      ));
                    });
                    await _save();
                    await _scheduleAll();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = DeenLifeApp.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text('رفيق اليوم', style: TextStyle(fontWeight: FontWeight.bold, color: app.globalText)),
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: () => _addTask(defaultSec: SectionType.custom),
              backgroundColor: app.globalText,
              foregroundColor: app.globalBg,
              icon: const Icon(Icons.add_rounded),
              label: const Text('إضافة مهمة', style: TextStyle(fontWeight: FontWeight.bold)),
            )
          : null,
      body: switch (_tab) {
        0 => _buildSections(),
        1 => _buildStudyAndExams(),
        2 => _buildAlarmsList(),
        3 => const FocusTab(),
        _ => _buildMoreTab(),
      },
      bottomNavigationBar: NavigationBar(
        backgroundColor: app.globalBg,
        indicatorColor: app.globalText.withOpacity(0.15),
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: Icon(Icons.view_agenda_rounded, color: app.globalText), label: 'الأقسام'),
          NavigationDestination(icon: Icon(Icons.school_rounded, color: app.globalText), label: 'المذاكرة'),
          NavigationDestination(icon: Icon(Icons.alarm_rounded, color: app.globalText), label: 'المنبهات'),
          NavigationDestination(icon: Icon(Icons.timer_rounded, color: app.globalText), label: 'التركيز'),
          NavigationDestination(icon: Icon(Icons.settings_rounded, color: app.globalText), label: 'الأذونات'),
        ],
      ),
    );
  }

  Widget _buildSections() {
    final app = DeenLifeApp.of(context)!;
    final secs = _filter != null ? [_filter!] : [SectionType.prayer, SectionType.study, SectionType.health, SectionType.custom];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip(null, 'الكل', Icons.apps_rounded),
              ...SectionType.values.map((s) => _chip(s, s.label, s.icon)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...secs.map((sec) {
          final tasks = _all.where((t) => t.section == sec).toList()
            ..sort((a, b) => (a.sh * 60 + a.sm).compareTo(b.sh * 60 + b.sm));
          final done = tasks.where((t) => t.done).length;
          final bg = app.secBg[sec]!;
          final tx = app.secText[sec]!;
          final ac = app.secAcc[sec]!;
          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ac.withOpacity(0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: ac.withOpacity(0.2),
                      child: Icon(sec.icon, color: ac, size: 17),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(sec.label,
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: tx)),
                    ),
                    Text('$done / ${tasks.length}',
                        style: TextStyle(color: ac, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: tasks.isEmpty ? 0 : done / tasks.length,
                    minHeight: 5,
                    backgroundColor: tx.withOpacity(0.12),
                    color: ac,
                  ),
                ),
                const SizedBox(height: 10),
                if (tasks.isEmpty)
                  Text('لا توجد عناصر بعد', style: TextStyle(color: tx.withOpacity(0.6), fontSize: 13)),
                ...tasks.map((t) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: ac.withOpacity(t.done ? 0.15 : 0.45)),
                      ),
                      child: ListTile(
                        dense: true,
                        leading: Checkbox(
                          value: t.done,
                          activeColor: ac,
                          checkColor: Colors.black,
                          onChanged: (_) async {
                            setState(() => t.done = !t.done);
                            await _save();
                          },
                        ),
                        title: Text(
                          t.title,
                          style: TextStyle(
                            color: t.done ? tx.withOpacity(0.4) : tx,
                            fontWeight: FontWeight.w600,
                            decoration: t.done ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        subtitle: Text('${_fmt(t.sh, t.sm)} ← ${_fmt(t.eh, t.em)} • منبه إجباري',
                            style: TextStyle(color: ac, fontSize: 12)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.access_time_filled_rounded, color: ac, size: 20),
                              onPressed: () => _editTime(
                                title: t.title,
                                sh: t.sh,
                                sm: t.sm,
                                eh: t.eh,
                                em: t.em,
                                onSave: (a, b, c, d) {
                                  t.sh = a;
                                  t.sm = b;
                                  t.eh = c;
                                  t.em = d;
                                },
                              ),
                            ),
                            if (t.section == SectionType.custom)
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: Colors.redAccent, size: 20),
                                onPressed: () async {
                                  setState(() => _custom.removeWhere((x) => x.id == t.id));
                                  await _save();
                                  await _scheduleAll();
                                },
                              ),
                          ],
                        ),
                      ),
                    )),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildStudyAndExams() {
    final app = DeenLifeApp.of(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('خطة 14 يوم')),
                  selected: _studySubTab == 0,
                  selectedColor: app.globalText,
                  labelStyle: TextStyle(
                    color: _studySubTab == 0 ? app.globalBg : app.globalText,
                    fontWeight: FontWeight.bold,
                  ),
                  backgroundColor: app.globalBg,
                  side: BorderSide(color: app.globalText.withOpacity(0.3)),
                  onSelected: (_) => setState(() => _studySubTab = 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('جدول الامتحانات 2027')),
                  selected: _studySubTab == 1,
                  selectedColor: app.globalText,
                  labelStyle: TextStyle(
                    color: _studySubTab == 1 ? app.globalBg : app.globalText,
                    fontWeight: FontWeight.bold,
                  ),
                  backgroundColor: app.globalBg,
                  side: BorderSide(color: app.globalText.withOpacity(0.3)),
                  onSelected: (_) => setState(() => _studySubTab = 1),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _studySubTab == 0 ? _buildStudyPlan() : _buildExamsList()),
      ],
    );
  }

  Widget _buildStudyPlan() {
    final app = DeenLifeApp.of(context)!;
    final done = _studyDays.where((e) => e.done).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: app.globalText.withOpacity(0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('جدول النجاح - For Prep 3 (إنجاز $done / 14)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: app.globalText)),
              const SizedBox(height: 6),
              Text(
                'نصائح مهمة: حل أسئلة بعد كل درس • مراجعة الإنجليزي يومياً • وقت للقوانين والتعريفات • الجمعة امتحان شامل • عدم تأجيل أي درس.',
                style: TextStyle(color: app.globalText.withOpacity(0.75), fontSize: 12, height: 1.4),
              ),
            ],
          ),
        ),
        ..._studyDays.map((s) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF3B82F6).withOpacity(s.done ? 0.2 : 0.55),
                ),
              ),
              child: ListTile(
                dense: true,
                leading: Checkbox(
                  value: s.done,
                  activeColor: const Color(0xFF3B82F6),
                  onChanged: (_) async {
                    setState(() => s.done = !s.done);
                    await _save();
                  },
                ),
                title: Text(
                  s.title,
                  style: TextStyle(
                    color: s.done ? app.globalText.withOpacity(0.4) : app.globalText,
                    fontWeight: FontWeight.w600,
                    decoration: s.done ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: Text('${_fmt(s.sh, s.sm)} ← ${_fmt(s.eh, s.em)} • منبه إجباري',
                    style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 12)),
                trailing: IconButton(
                  icon: const Icon(Icons.access_time_filled_rounded,
                      color: Color(0xFF3B82F6), size: 20),
                  onPressed: () => _editTime(
                    title: s.title,
                    sh: s.sh,
                    sm: s.sm,
                    eh: s.eh,
                    em: s.em,
                    onSave: (a, b, c, d) {
                      s.sh = a;
                      s.sm = b;
                      s.eh = c;
                      s.em = d;
                    },
                  ),
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildExamsList() {
    final app = DeenLifeApp.of(context)!;
    final now = DateTime.now();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFD4AF37).withOpacity(0.6)),
          ),
          child: Text(
            'جدول امتحانات الفصل الدراسي الأول (2026 / 2027) - الصف الثالث الإعدادي + مواعيد اللغات',
            style: TextStyle(color: app.globalText, fontWeight: FontWeight.bold, fontSize: 13),
          ),
        ),
        ..._exams.map((ex) {
          final examDate = DateTime(ex.year, ex.month, ex.day);
          final daysLeft = examDate.difference(DateTime(now.year, now.month, now.day)).inDays;
          final ac = ex.isLeave
              ? Colors.amber
              : (ex.isLanguage ? const Color(0xFF8B5CF6) : const Color(0xFF10B981));
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ac.withOpacity(0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(ex.isLeave ? Icons.holiday_rounded : Icons.event_available_rounded,
                        color: ac, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(ex.subject,
                          style: TextStyle(
                              color: app.globalText, fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                    if (!ex.isLeave && daysLeft >= 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: ac.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text('باقي $daysLeft يوم',
                            style: TextStyle(color: ac, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(ex.dateLabel,
                    style: TextStyle(color: app.globalText.withOpacity(0.85), fontSize: 12)),
                if (!ex.isLeave)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'الوقت: ${_fmt(ex.sh, ex.sm)} ← ${_fmt(ex.eh, ex.em)} (منبه تلقائي)',
                      style: TextStyle(color: ac, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _chip(SectionType? sec, String label, IconData icon) {
    final app = DeenLifeApp.of(context)!;
    final sel = _filter == sec;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ChoiceChip(
        avatar: Icon(icon, size: 16, color: sel ? app.globalBg : app.globalText),
        label: Text(label),
        selected: sel,
        selectedColor: app.globalText,
        labelStyle: TextStyle(color: sel ? app.globalBg : app.globalText, fontWeight: FontWeight.bold),
        backgroundColor: app.globalBg,
        side: BorderSide(color: app.globalText.withOpacity(0.3)),
        onSelected: (_) => setState(() => _filter = sec),
      ),
    );
  }

  Widget _buildAlarmsList() {
    final app = DeenLifeApp.of(context)!;
    final all = [..._all]..sort((a, b) => (a.sh * 60 + a.sm).compareTo(b.sh * 60 + b.sm));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: app.globalText.withOpacity(0.35)),
          ),
          child: Text(
            'كل المنبهات إجبارية: الصلوات + جدول المذاكرة (14 يوم) + جدول الامتحانات + مهامك الخاصة.',
            style: TextStyle(color: app.globalText, fontSize: 13),
          ),
        ),
        ...all.map((t) {
          final ac = app.secAcc[t.section]!;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ac.withOpacity(0.45)),
            ),
            child: Row(
              children: [
                Icon(t.section.icon, color: ac, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title,
                          style: TextStyle(color: app.globalText, fontWeight: FontWeight.w600)),
                      Text(
                        '${t.section.label} • ${_fmt(t.sh, t.sm)} ← ${_fmt(t.eh, t.em)}',
                        style: TextStyle(color: app.globalText.withOpacity(0.7), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _editTime(
                    title: t.title,
                    sh: t.sh,
                    sm: t.sm,
                    eh: t.eh,
                    em: t.em,
                    onSave: (a, b, c, d) {
                      t.sh = a;
                      t.sm = b;
                      t.eh = c;
                      t.em = d;
                    },
                  ),
                  child: Text('تعديل', style: TextStyle(color: app.globalText)),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMoreTab() {
    final app = DeenLifeApp.of(context)!;
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            labelColor: app.globalText,
            unselectedLabelColor: app.globalText.withOpacity(0.5),
            indicatorColor: app.globalText,
            tabs: const [Tab(text: 'الأذونات'), Tab(text: 'الألوان'), Tab(text: 'الأذكار')],
          ),
          Expanded(
            child: TabBarView(
              children: [const PermissionsTab(), ColorTab(app: app), _buildAdhkar()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdhkar() {
    final app = DeenLifeApp.of(context)!;
    const list = [
      'سبحان الله وبحمده، سبحان الله العظيم',
      'لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير',
      'اللهم صل وسلم على نبينا محمد',
      'أستغفر الله العظيم وأتوب إليه',
      'حسبي الله لا إله إلا هو عليه توكلت وهو رب العرش العظيم',
    ];
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: app.globalText.withOpacity(0.3)),
        ),
        child: Text(list[i], style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: app.globalText)),
      ),
    );
  }
}

class PermissionsTab extends StatefulWidget {
  const PermissionsTab({super.key});
  @override
  State<PermissionsTab> createState() => _PermissionsTabState();
}

class _PermissionsTabState extends State<PermissionsTab> with WidgetsBindingObserver {
  Map<String, bool> _st = {};
  final Map<String, bool> _wanted = {};

  final _items = const [
    ('overlay', 'الظهور فوق التطبيقات (Overlay)', Icons.layers_rounded),
    ('accessibility', 'خدمة إمكانية الوصول (Accessibility)', Icons.accessibility_new_rounded),
    ('usage', 'الوصول لاستخدام التطبيقات (Usage)', Icons.bar_chart_rounded),
    ('exactAlarm', 'المنبهات الدقيقة (Exact Alarm)', Icons.alarm_on_rounded),
    ('battery', 'تجاهل تحسين البطارية', Icons.battery_charging_full_rounded),
    ('notifications', 'الإشعارات', Icons.notifications_active_rounded),
    ('fullScreen', 'تنبيهات الشاشة الكاملة', Icons.fullscreen_rounded),
    ('writeSettings', 'تعديل إعدادات النظام', Icons.settings_suggest_rounded),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final res = await SystemService.status();
    if (mounted) setState(() => _st = res);
  }

  Future<void> _askAll() async {
    await SystemService.requestRuntime([
      'android.permission.POST_NOTIFICATIONS',
      'android.permission.CAMERA',
      'android.permission.RECORD_AUDIO',
      'android.permission.ACCESS_FINE_LOCATION',
      'android.permission.ACCESS_COARSE_LOCATION',
      'android.permission.READ_CONTACTS',
      'android.permission.READ_SMS',
      'android.permission.READ_EXTERNAL_STORAGE',
      'android.permission.WRITE_EXTERNAL_STORAGE',
    ]);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final app = DeenLifeApp.of(context)!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: app.globalText.withOpacity(0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الوصول الكامل للنظام (Full Access)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: app.globalText)),
              const SizedBox(height: 6),
              Text(
                'فعّل اللي إنت عايزه من الصلاحيات. الصلاحيات المتقدمة بتتفتح من شاشة النظام المخصصة.',
                style: TextStyle(color: app.globalText.withOpacity(0.75), fontSize: 12),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: app.globalText,
                    foregroundColor: app.globalBg,
                  ),
                  onPressed: _askAll,
                  icon: const Icon(Icons.verified_user_rounded),
                  label: const Text('طلب أذونات الجهاز (كاميرا/مايك/موقع...)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
        ..._items.map((it) {
          final key = it.$1;
          final granted = _st[key] ?? false;
          final wanted = _wanted[key] ?? true;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: granted ? Colors.greenAccent : app.globalText.withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(it.$3, color: granted ? Colors.greenAccent : app.globalText),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(it.$2,
                          style: TextStyle(
                              color: app.globalText, fontWeight: FontWeight.w600, fontSize: 13)),
                      Text(granted ? 'الحالة: مفعّل ✅' : 'الحالة: مقفول ❌',
                          style: TextStyle(
                              color: granted ? Colors.greenAccent : Colors.redAccent, fontSize: 11)),
                    ],
                  ),
                ),
                Switch(value: wanted, onChanged: (v) => setState(() => _wanted[key] = v)),
                TextButton(
                  onPressed: () async {
                    await SystemService.open(key);
                  },
                  child: Text(granted ? 'إدارة' : 'تفعيل', style: TextStyle(color: app.globalText)),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

class ColorTab extends StatefulWidget {
  final _DeenLifeAppState app;
  const ColorTab({super.key, required this.app});
  @override
  State<ColorTab> createState() => _ColorTabState();
}

class _ColorTabState extends State<ColorTab> {
  int _target = -1;
  int _slot = 0;

  static const presets = [
    Color(0xFF000000),
    Color(0xFFFFFFFF),
    Color(0xFF10B981),
    Color(0xFF3B82F6),
    Color(0xFFD4AF37),
    Color(0xFFEF4444),
    Color(0xFF8B5CF6),
    Color(0xFFF59E0B),
    Color(0xFF14B8A6),
    Color(0xFF1E293B),
    Color(0xFF111111),
  ];

  Color get _cur {
    final a = widget.app;
    if (_target == -1) return _slot == 0 ? a.globalBg : a.globalText;
    final s = SectionType.values[_target];
    return _slot == 0 ? a.secBg[s]! : _slot == 1 ? a.secText[s]! : a.secAcc[s]!;
  }

  void _set(Color c) {
    widget.app.updateColors(() {
      final a = widget.app;
      if (_target == -1) {
        if (_slot == 0) {
          a.secBg.updateAll((_, __) => c);
        } else {
          a.secText.updateAll((_, __) => c);
        }
      } else {
        final s = SectionType.values[_target];
        if (_slot == 0) a.secBg[s] = c;
        if (_slot == 1) a.secText[s] = c;
        if (_slot == 2) a.secAcc[s] = c;
      }
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = _cur;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('العام كله'),
              selected: _target == -1,
              onSelected: (_) => setState(() => _target = -1),
            ),
            ...List.generate(
              SectionType.values.length,
              (i) => ChoiceChip(
                label: Text(SectionType.values[i].label),
                selected: _target == i,
                onSelected: (_) => setState(() => _target = i),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('الخلفية'),
              selected: _slot == 0,
              onSelected: (_) => setState(() => _slot = 0),
            ),
            if (_target != -1)
              ChoiceChip(
                label: const Text('لون الخط'),
                selected: _slot == 1,
                onSelected: (_) => setState(() => _slot = 1),
              ),
            if (_target != -1)
              ChoiceChip(
                label: const Text('لون التمييز'),
                selected: _slot == 2,
                onSelected: (_) => setState(() => _slot = 2),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: presets
              .map((p) => GestureDetector(
                    onTap: () => _set(p),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: p,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white54, width: 2),
                      ),
                    ),
                  ))
              .toList(),
        ),
        const SizedBox(height: 16),
        _slider('أحمر', c.red.toDouble(), (v) => _set(Color.fromARGB(255, v.round(), c.green, c.blue))),
        _slider('أخضر', c.green.toDouble(), (v) => _set(Color.fromARGB(255, c.red, v.round(), c.blue))),
        _slider('أزرق', c.blue.toDouble(), (v) => _set(Color.fromARGB(255, c.red, c.green, v.round()))),
        const SizedBox(height: 10),
        Container(
          height: 44,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white54),
          ),
          alignment: Alignment.center,
          child: Text(
            'معاينة اللون',
            style: TextStyle(
              color: c.computeLuminance() > 0.5 ? Colors.black : Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _slider(String label, double val, ValueChanged<double> on) {
    return Row(
      children: [
        SizedBox(
          width: 46,
          child: Text(label, style: TextStyle(color: widget.app.globalText, fontSize: 12)),
        ),
        Expanded(
          child: Slider(value: val.clamp(0, 255), min: 0, max: 255, onChanged: on),
        ),
      ],
    );
  }
}

class FocusTab extends StatefulWidget {
  const FocusTab({super.key});
  @override
  State<FocusTab> createState() => _FocusTabState();
}

class _FocusTabState extends State<FocusTab> {
  int _mins = 25;
  @override
  Widget build(BuildContext context) {
    final a = DeenLifeApp.of(context)!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: a.globalText.withOpacity(0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_rounded, color: a.globalText, size: 26),
                  const SizedBox(width: 8),
                  Text('وضع التركيز الصارم',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 17, color: a.globalText)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'يقفل شاشة الموبايل على العداد التنازلي لحد ما الجلسة تخلص.',
                style: TextStyle(color: a.globalText.withOpacity(0.75), fontSize: 12),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          children: [15, 25, 45, 60]
              .map((m) => ChoiceChip(
                    label: Text('$m دقيقة'),
                    selected: _mins == m,
                    selectedColor: a.globalText,
                    labelStyle: TextStyle(color: _mins == m ? a.globalBg : a.globalText),
                    onSelected: (_) => setState(() => _mins = m),
                  ))
              .toList(),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: a.globalText,
              foregroundColor: a.globalBg,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => FocusSessionScreen(minutes: _mins)),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('ابدأ التركيز الآن',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
      ],
    );
  }
}

class FocusSessionScreen extends StatefulWidget {
  final int minutes;
  const FocusSessionScreen({super.key, required this.minutes});
  @override
  State<FocusSessionScreen> createState() => _FocusSessionScreenState();
}

class _FocusSessionScreenState extends State<FocusSessionScreen> {
  late int _rem;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    SystemService.startLock();
    _rem = widget.minutes * 60;
    _t = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_rem > 0) {
        setState(() => _rem--);
      } else {
        timer.cancel();
        NotificationService.showNow(
          id: 999,
          title: 'خلصت جلسة التركيز!',
          body: 'برافو عليك',
        );
        SystemService.stopLock();
        if (mounted) Navigator.pop(context);
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    SystemService.stopLock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mm = (_rem ~/ 60).toString().padLeft(2, '0');
    final ss = (_rem % 60).toString().padLeft(2, '0');
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_clock_rounded, size: 64, color: Colors.white),
                const SizedBox(height: 16),
                const Text('وضع التركيز شغال',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 20),
                Text('$mm:$ss',
                    style: const TextStyle(
                        fontSize: 72,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 4)),
                const SizedBox(height: 30),
                OutlinedButton(
                  onPressed: () {
                    _t?.cancel();
                    SystemService.stopLock();
                    Navigator.pop(context);
                  },
                  child: const Text('إيقاف مبكر', style: TextStyle(color: Colors.redAccent)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BlockingAlarmScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  const BlockingAlarmScreen({super.key, required this.title, required this.subtitle});

  @override
  State<BlockingAlarmScreen> createState() => _BlockingAlarmScreenState();
}

class _BlockingAlarmScreenState extends State<BlockingAlarmScreen> {
  @override
  void initState() {
    super.initState();
    SystemService.startLock();
  }

  Future<void> _close() async {
    await SystemService.stopLock();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_rounded, size: 64, color: Colors.white),
                const SizedBox(height: 16),
                Text(
                  'حان وقت: ${widget.title}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(height: 10),
                Text(widget.subtitle, style: const TextStyle(color: Colors.white70, fontSize: 15)),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: _close,
                    child: const Text('إغلاق القفل',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
