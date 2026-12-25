import 'package:flutter/material.dart';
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

class DeenLifeApp extends StatelessWidget {
  const DeenLifeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'رفيق اليوم',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B6E4F),
          primary: const Color(0xFF0B6E4F),
          secondary: const Color(0xFFC9A227),
          surface: const Color(0xFFF7F9F6),
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        );
      },
      home: const HomeScreen(),
    );
  }
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await _plugin.initialize(settings);

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestExactAlarmsPermission();
  }

  static Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const androidDetails = AndroidNotificationDetails(
      'deen_channel',
      'تذكيرات اليوم',
      channelDescription: 'منبهات الصلاة والمذاكرة والأكل والشرب',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduled,
      const NotificationDetails(android: androidDetails),
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}

enum TaskType { prayer, study, meal, water, sleep }

class LifeTask {
  String title;
  int hour;
  int minute;
  TaskType type;
  bool done;

  LifeTask({
    required this.title,
    required this.hour,
    required this.minute,
    required this.type,
    this.done = false,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  final List<LifeTask> _tasks = [
    LifeTask(title: 'صلاة الفجر', hour: 5, minute: 0, type: TaskType.prayer),
    LifeTask(
        title: 'مذاكرة (جلسة تركيز 45 دقيقة)',
        hour: 7,
        minute: 30,
        type: TaskType.study),
    LifeTask(
        title: 'فطار صحي + كوب ماء', hour: 9, minute: 0, type: TaskType.meal),
    LifeTask(
        title: 'صلاة الظهر', hour: 12, minute: 30, type: TaskType.prayer),
    LifeTask(
        title: 'شرب ماء (كوبين)', hour: 14, minute: 0, type: TaskType.water),
    LifeTask(
        title: 'صلاة العصر', hour: 15, minute: 45, type: TaskType.prayer),
    LifeTask(
        title: 'مذاكرة (مراجعة)',
        hour: 16,
        minute: 30,
        type: TaskType.study),
    LifeTask(
        title: 'صلاة المغرب', hour: 18, minute: 15, type: TaskType.prayer),
    LifeTask(
        title: 'صلاة العشاء', hour: 19, minute: 45, type: TaskType.prayer),
    LifeTask(
        title: 'عشاء خفيف + راحة', hour: 20, minute: 15, type: TaskType.meal),
    LifeTask(title: 'نوم مبكر', hour: 22, minute: 30, type: TaskType.sleep),
  ];

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    for (var i = 0; i < _tasks.length; i++) {
      _tasks[i].done = prefs.getBool('task_$i') ?? false;
    }
    setState(() {});
  }

  Future<void> _toggleTask(int i, bool val) async {
    setState(() => _tasks[i].done = val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('task_$i', val);
  }

  Future<void> _scheduleAll() async {
    for (var i = 0; i < _tasks.length; i++) {
      final t = _tasks[i];
      await NotificationService.scheduleDaily(
        id: i + 100,
        title: 'تذكير: ${t.title}',
        body: 'حان وقت ${t.title} - حافظ على تنظيم يومك',
        hour: t.hour,
        minute: t.minute,
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم ضبط جميع المنبهات بنجاح ✅')),
    );
  }

  IconData _iconFor(TaskType type) {
    switch (type) {
      case TaskType.prayer:
        return Icons.mosque_rounded;
      case TaskType.study:
        return Icons.menu_book_rounded;
      case TaskType.meal:
        return Icons.restaurant_rounded;
      case TaskType.water:
        return Icons.water_drop_rounded;
      case TaskType.sleep:
        return Icons.bedtime_rounded;
    }
  }

  Color _colorFor(TaskType type) {
    switch (type) {
      case TaskType.prayer:
        return const Color(0xFF0B6E4F);
      case TaskType.study:
        return const Color(0xFF1D4E89);
      case TaskType.meal:
        return const Color(0xFFB26A00);
      case TaskType.water:
        return const Color(0xFF0288D1);
      case TaskType.sleep:
        return const Color(0xFF4A4E69);
    }
  }

  String _formatTime(int h, int m) {
    final mm = m.toString().padLeft(2, '0');
    final period = h >= 12 ? 'م' : 'ص';
    final hour12 = h % 12 == 0 ? 12 : h % 12;
    return '$hour12:$mm $period';
  }

  @override
  Widget build(BuildContext context) {
    final doneCount = _tasks.where((t) => t.done).length;
    final progress = _tasks.isEmpty ? 0.0 : doneCount / _tasks.length;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B6E4F),
        foregroundColor: Colors.white,
        title: const Text('رفيق اليوم',
            style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_active_rounded),
            tooltip: 'ضبط كل المنبهات',
            onPressed: _scheduleAll,
          ),
        ],
      ),
      body: _index == 0
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0B6E4F), Color(0xFF14967F)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'بسم الله، نظّم يومك لله',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'أنجزت $doneCount من ${_tasks.length} مهام',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 10,
                          backgroundColor: Colors.white24,
                          color: const Color(0xFFC9A227),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ...List.generate(_tasks.length, (i) {
                  final t = _tasks[i];
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.grey.shade200),
                    ),
                    child: CheckboxListTile(
                      value: t.done,
                      onChanged: (v) => _toggleTask(i, v ?? false),
                      activeColor: const Color(0xFF0B6E4F),
                      secondary: CircleAvatar(
                        backgroundColor: _colorFor(t.type).withValues(alpha: 0.12),
                        child: Icon(_iconFor(t.type), color: _colorFor(t.type)),
                      ),
                      title: Text(
                        t.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          decoration:
                              t.done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      subtitle: Text(_formatTime(t.hour, t.minute)),
                    ),
                  );
                }),
              ],
            )
          : _buildAdhkarTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.checklist_rounded), label: 'اليوم'),
          NavigationDestination(
              icon: Icon(Icons.auto_stories_rounded), label: 'أذكار'),
        ],
      ),
    );
  }

  Widget _buildAdhkarTab() {
    const adhkar = [
      'سبحان الله وبحمده، سبحان الله العظيم',
      'لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير',
      'اللهم صل وسلم على نبينا محمد',
      'أستغفر الله العظيم وأتوب إليه',
      'حسبي الله لا إله إلا هو عليه توكلت وهو رب العرش العظيم',
    ];
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: adhkar.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) => Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE0E7E3)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            adhkar[i],
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
