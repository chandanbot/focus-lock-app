import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://qmnuhdootwkavgeonqim.supabase.co',
    publishableKey: 'sb_publishable_tgShqVp9HlBhA8Ttv8qisQ_UIgZPfyp',
  );
  runApp(const FocusLockApp());
}

bool appIsDark = true;
Color get bg => appIsDark ? Color(0xFF000000) : Color(0xFFFFFFFF);
Color get panel => appIsDark ? Color(0xFF111111) : Color(0xFFF4F6FA);
Color get muted => appIsDark ? Color(0xFFB0B0B0) : Color(0xFF626B78);
Color adaptiveSurface(int dark, int light) => Color(appIsDark ? dark : light);
const purple = Color(0xFF7560E8), mint = Color(0xFF16A98A);
const native = MethodChannel('focus_lock/native');

class InstalledApp {
  InstalledApp({required this.name, required this.packageName});
  final String name;
  final String packageName;
  factory InstalledApp.fromMap(Map<dynamic, dynamic> map) => InstalledApp(
    name: map['name'] as String? ?? 'Unknown app',
    packageName: map['packageName'] as String? ?? '',
  );
}

class FocusRecord {
  FocusRecord({required this.date, required this.minutes});
  final DateTime date;
  final int minutes;
  String encode() => '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}|$minutes';
  static FocusRecord? decode(String value) {
    final parts = value.split('|');
    if (parts.length != 2) return null;
    final date = DateTime.tryParse(parts[0]);
    final minutes = int.tryParse(parts[1]);
    if (date == null || minutes == null || minutes <= 0) return null;
    return FocusRecord(date: date, minutes: minutes);
  }
}

class FocusLockApp extends StatefulWidget {
  const FocusLockApp({super.key});
  @override
  State<FocusLockApp> createState() => _FocusLockAppState();
}

class _FocusLockAppState extends State<FocusLockApp> {
  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => appIsDark = prefs.getBool('isDarkTheme') ?? true);
  }

  Future<void> _toggleTheme() async {
    setState(() => appIsDark = !appIsDark);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkTheme', appIsDark);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AntiBlocker',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      brightness: appIsDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: purple,
        brightness: appIsDark ? Brightness.dark : Brightness.light,
        surface: bg,
      ),
      fontFamily: 'Roboto',
      snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating),
    ),
    home: AuthGate(child: FocusHome(onThemeChanged: _toggleTheme)),
  );
}

class FocusHome extends StatefulWidget {
  const FocusHome({super.key, required this.onThemeChanged});
  final VoidCallback onThemeChanged;
  @override
  State<FocusHome> createState() => _FocusHomeState();
}

class _FocusHomeState extends State<FocusHome> with WidgetsBindingObserver {
  int tab = 0, minutes = 25, remaining = 0, sessions = 0, totalFocusMinutes = 0, dailyGoalMinutes = 120;
  List<FocusRecord> focusHistory = [];
  bool running = false, complete = false, accessibilityEnabled = false, loadingApps = true;
  Timer? ticker;
  List<InstalledApp> apps = [];
  Set<String> chosen = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSaved().then((_) => _restoreActiveSession());
    _loadApps();
    _checkAccessibility();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAccessibility();
  }

  Future<void> _loadSaved() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      sessions = p.getInt('sessions') ?? 0;
      totalFocusMinutes = p.getInt('totalFocusMinutes') ?? 0;
      dailyGoalMinutes = (p.getInt('dailyGoalMinutes') ?? 120).clamp(15, 600);
      focusHistory = (p.getStringList('focusHistory') ?? [])
          .map(FocusRecord.decode).whereType<FocusRecord>().toList();
      minutes = (p.getInt('savedMinutes') ?? 25).clamp(1, 240);
      remaining = (p.getInt('pausedRemaining') ?? 0).clamp(0, 14400);
      chosen = (p.getStringList('chosen') ?? []).toSet();
    });
  }

  Future<void> _restoreActiveSession() async {
    try {
      final session = await native.invokeMethod<Map<dynamic, dynamic>>('getActiveFocusSession');
      if (!mounted || session == null) return;
      final endAt = (session['endAtMillis'] as num?)?.toInt() ?? 0;
      final secondsLeft = ((endAt - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
      if (secondsLeft <= 0) return;
      final savedPackages = (session['packages'] as List<dynamic>? ?? []).cast<String>();
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        remaining = secondsLeft;
        minutes = (secondsLeft / 60).ceil().clamp(1, 240).toInt();
        chosen = savedPackages.toSet();
        running = true;
        complete = false;
      });
      await p.setStringList('chosen', savedPackages);
      await p.setInt('pausedRemaining', 0);
      _tick();
    } catch (_) {
      // A missing native channel is expected on unsupported platforms.
    }
  }

  Future<void> _loadApps() async {
    try {
      final raw = await native.invokeMethod<List<dynamic>>('getInstalledApps');
      final found = (raw ?? []).map((e) => InstalledApp.fromMap(Map<dynamic, dynamic>.from(e as Map))).toList();
      if (!mounted) return;
      setState(() { apps = found; loadingApps = false; });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => loadingApps = false);
      _message('Apps load nahi hue: ${e.message ?? e.code}');
    } on MissingPluginException {
      if (!mounted) return;
      setState(() => loadingApps = false);
      _message('Android native setup abhi complete nahi hua. Android device par run karein.');
    }
  }

  Future<void> _checkAccessibility() async {
    try {
      final enabled = await native.invokeMethod<bool>('isAccessibilityEnabled') ?? false;
      if (mounted) setState(() => accessibilityEnabled = enabled);
    } catch (_) {}
  }

  Future<void> _saveChosen() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList('chosen', chosen.toList());
  }

  Future<void> _savePausedTimer(int seconds) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('savedMinutes', minutes);
    await p.setInt('pausedRemaining', seconds);
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
  }

  Future<void> _showCustomDurationDialog() async {
    final controller = TextEditingController(
      text: ([15, 25, 45, 60].contains(minutes)) ? '' : minutes.toString(),
    );
    final customMinutes = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Custom focus time'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Minutes',
            hintText: 'Enter 1 to 240 minutes',
            suffixText: 'min',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              if (value == null || value < 1 || value > 240) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Please enter 1 to 240 minutes.')),
                );
                return;
              }
              Navigator.pop(dialogContext, value);
            },
            child: Text('Set time'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (customMinutes != null && mounted) {
      setState(() => minutes = customMinutes);
    }
  }

  Future<void> _openAccessibilitySettings() async {
    try {
      await native.invokeMethod('openAccessibilitySettings');
    } catch (_) { _message('Accessibility settings Android device par hi available hain.'); }
  }

  Future<void> _activateNativeLock(int seconds) async {
    await native.invokeMethod('startFocusLock', {
      'durationSeconds': seconds,
      'packages': chosen.toList(),
    });
  }

  Future<void> _start() async {
    if (chosen.isEmpty) {
      _message('Pehle Apps tab mein distracting apps select karo.');
      setState(() => tab = 1);
      return;
    }
    if (!accessibilityEnabled) {
      _message('App blocking ke liye Focus Lock Accessibility permission enable karo.');
      await _openAccessibilitySettings();
      return;
    }
    try {
      await _activateNativeLock(minutes * 60);
      if (!mounted) return;
      setState(() { remaining = minutes * 60; running = true; complete = false; tab = 0; });
      await _savePausedTimer(0);
      _tick();
    } on PlatformException catch (e) {
      _message('Focus session start nahi hua: ${e.message ?? e.code}');
    }
  }

  void _tick() {
    ticker?.cancel();
    ticker = Timer.periodic(Duration(seconds: 1), (t) async {
      if (!mounted) return;
      if (remaining <= 1) {
        t.cancel();
        setState(() { remaining = 0; running = false; complete = true; sessions++; });
        final p = await SharedPreferences.getInstance();
        final record = FocusRecord(date: DateTime.now(), minutes: minutes);
        focusHistory.add(record);
        totalFocusMinutes += minutes;
        await p.setInt('sessions', sessions);
        await p.setInt('totalFocusMinutes', totalFocusMinutes);
        await p.setInt('dailyGoalMinutes', dailyGoalMinutes);
        await p.setStringList('focusHistory', focusHistory.map((e) => e.encode()).toList());
        await p.setInt('pausedRemaining', 0);
        try { await native.invokeMethod('stopFocusLock'); } catch (_) {}
        _message('Focus session complete! Shabash 🎉');
      } else { setState(() => remaining--); }
    });
  }

  Future<void> _pause() async {
    ticker?.cancel();
    if (mounted) setState(() => running = false);
    // Keep the remaining time if Android closes the app while it is paused.
    await _savePausedTimer(remaining);
    try { await native.invokeMethod('stopFocusLock'); } catch (_) {}
  }

  Future<void> _resume() async {
    if (remaining <= 0) return;
    if (!accessibilityEnabled) { await _openAccessibilitySettings(); return; }
    try {
      await _activateNativeLock(remaining);
      if (mounted) {
        setState(() => running = true);
        await _savePausedTimer(0);
        _tick();
      }
    } on PlatformException catch (e) { _message('Resume nahi hua: ${e.message ?? e.code}'); }
  }

  Future<void> _end() async {
    ticker?.cancel();
    try { await native.invokeMethod('stopFocusLock'); } catch (_) {}
    await _savePausedTimer(0);
    if (mounted) setState(() { running = false; remaining = 0; complete = false; });
  }

  String get clock {
    final n = (running || remaining > 0) ? remaining : minutes * 60;
    return '${(n ~/ 60).toString().padLeft(2, '0')}:${(n % 60).toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: bg,
    body: DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
        adaptiveSurface(0xFF101A2D, 0xFFF3F5FA), bg,
        adaptiveSurface(0xFF090E19, 0xFFFFFFFF),
      ])),
      child: SafeArea(child: tab == 1 ? _appsPage() : tab == 2 ? _progressPage() : tab == 3 ? _settingsPage() : _homePage())),
    bottomNavigationBar: NavigationBar(
      height: 72, backgroundColor: adaptiveSurface(0xFF0D1626, 0xFFFFFFFF), indicatorColor: purple.withValues(alpha: .16),
      selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v),
      destinations: [
        NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'Focus'),
        NavigationDestination(icon: Icon(Icons.apps_rounded), label: 'Apps'),
        NavigationDestination(icon: Icon(Icons.insights_rounded), label: 'Progress'),
        NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Settings'),
      ],
    ),
  );

  Widget _header() => Row(children: [
    Container(width: 50, height: 50, decoration: BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF071A46), Color(0xFF111A3D), Color(0xFF301B73)]),
      borderRadius: BorderRadius.circular(16), border: Border.all(color: Color(0xFF38CFFF).withValues(alpha: .65)),
      boxShadow: [BoxShadow(color: Color(0xFF168BFF).withValues(alpha: .3), blurRadius: 18, offset: Offset(0, 6))]),
      child: Stack(alignment: Alignment.center, children: [
        Icon(Icons.shield_rounded, color: Color(0xFF55CFFF), size: 37),
        Icon(Icons.smartphone_rounded, color: Colors.white, size: 19),
        Positioned(right: 5, top: 5, child: Container(width: 14, height: 14,
          decoration: BoxDecoration(color: Color(0xFFFF5D68), shape: BoxShape.circle),
          child: Icon(Icons.block_rounded, color: Colors.white, size: 11))),
      ])),
    SizedBox(width: 13),
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('ANTIBLOCKER', style: TextStyle(fontSize: 13, letterSpacing: 2.1, fontWeight: FontWeight.w900)),
      SizedBox(height: 3), Text('Block Distractions • Stay Focused', style: TextStyle(color: muted, fontSize: 11)),
    ]),
    Spacer(),
    Container(decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withValues(alpha: .07))),
      child: IconButton(tooltip: 'Refresh permission status', onPressed: _checkAccessibility, icon: Icon(Icons.refresh_rounded, color: muted, size: 20))),
  ]);

  Widget _homePage() {
    final progress = (running || remaining > 0) ? 1 - remaining / (minutes * 60) : 0.0;
    return ListView(padding: EdgeInsets.fromLTRB(22, 18, 22, 28), children: [
      _header(), SizedBox(height: 30),
      Text('Make space for\nwhat matters.', style: TextStyle(fontSize: 31, height: 1.12, letterSpacing: -.8, fontWeight: FontWeight.w900)),
      SizedBox(height: 9),
      Text('Less distraction. More meaningful progress.', style: TextStyle(color: muted, fontSize: 13)),
      SizedBox(height: 22),
      Container(padding: EdgeInsets.all(20), decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [adaptiveSurface(0xFF1B2942, 0xFFF0F2F8), adaptiveSurface(0xFF111B2D, 0xFFFFFFFF), adaptiveSurface(0xFF101827, 0xFFF7F8FC)]), borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: .09)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .22), blurRadius: 28, offset: Offset(0, 14))]),
        child: Column(children: [
          Row(children: [
            Text('FOCUS SESSION', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.7, fontWeight: FontWeight.w700)),
            Spacer(),
            Text(running ? 'IN PROGRESS' : 'YOUR TIME', style: TextStyle(color: mint, fontSize: 10, fontWeight: FontWeight.w800)),
          ]),
          SizedBox(height: 24),
          SizedBox(width: 218, height: 218, child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(child: CircularProgressIndicator(value: progress, strokeWidth: 10,
              strokeCap: StrokeCap.round, backgroundColor: Colors.white.withValues(alpha: .07),
              valueColor: AlwaysStoppedAnimation(purple))),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text('TIME TO FOCUS', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.5)),
              SizedBox(height: 7),
              Text(clock, style: TextStyle(fontSize: 47, letterSpacing: -1.5, fontWeight: FontWeight.w900)),
              Text(running ? 'Stay in the zone' : 'minutes', style: TextStyle(color: muted, fontSize: 12)),
            ]),
          ])),
          SizedBox(height: 22),
          if (!running && remaining == 0) ...[
            Text('Choose your focus duration', style: TextStyle(color: muted, fontSize: 12)),
            SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              ...[15, 25, 45, 60].map((v) => ChoiceChip(
                label: Text('$v min'), selected: minutes == v,
                onSelected: (_) => setState(() => minutes = v),
                selectedColor: purple, backgroundColor: adaptiveSurface(0xFF24334D, 0xFFE9ECF4),
                side: BorderSide.none)),
              OutlinedButton.icon(
                onPressed: _showCustomDurationDialog,
                icon: Icon(Icons.edit_rounded, size: 16),
                label: Text([15, 25, 45, 60].contains(minutes)
                    ? 'Custom' : '$minutes min'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: [15, 25, 45, 60].contains(minutes) ? Colors.white : mint,
                  side: BorderSide(color: [15, 25, 45, 60].contains(minutes) ? muted : mint),
                ),
              ),
            ]),
          ],
          SizedBox(height: 20),
          if (running) Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _pause, icon: Icon(Icons.pause), label: Text('Pause'))),
            SizedBox(width: 10),
            Expanded(child: FilledButton.icon(onPressed: _end, icon: Icon(Icons.stop), label: Text('End'))),
          ]) else if (remaining > 0) Row(children: [
            Expanded(child: FilledButton.icon(onPressed: _resume, icon: Icon(Icons.play_arrow), label: Text('Resume'), style: FilledButton.styleFrom(backgroundColor: purple))),
            SizedBox(width: 10), Expanded(child: OutlinedButton(onPressed: _end, child: Text('End'))),
          ]) else SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _start, icon: Icon(Icons.play_arrow_rounded),
            label: Text('Start focusing', style: TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: purple, foregroundColor: Colors.white, elevation: 5, shadowColor: purple.withValues(alpha: .35), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: EdgeInsets.symmetric(vertical: 17)))),
        ]),
      ),
      SizedBox(height: 15),
      Container(padding: EdgeInsets.all(16), decoration: BoxDecoration(
        color: accessibilityEnabled ? mint.withValues(alpha: .09) : adaptiveSurface(0xFF30271F, 0xFFFFF3E3),
        borderRadius: BorderRadius.circular(18), border: Border.all(color: (accessibilityEnabled ? mint : Color(0xFFFFC078)).withValues(alpha: .18))),
        child: Row(children: [
          Icon(accessibilityEnabled ? Icons.verified_user_rounded : Icons.security_rounded,
            color: accessibilityEnabled ? mint : Color(0xFFFFC078)),
          SizedBox(width: 10),
          Expanded(child: Text(accessibilityEnabled ? 'Android app-blocking permission is enabled.' : 'Enable Accessibility permission to activate app blocking.',
            style: TextStyle(fontSize: 11, color: accessibilityEnabled ? mint : Color(0xFFFFC078)))),
          if (!accessibilityEnabled) TextButton(onPressed: _openAccessibilitySettings, child: Text('Enable')),
        ])),
      SizedBox(height: 15),
      Row(children: [
        Expanded(child: _stat(Icons.apps_rounded, chosen.length.toString(), 'Apps selected', purple)),
        SizedBox(width: 12),
        Expanded(child: _stat(Icons.local_fire_department_rounded, sessions.toString(), 'Sessions done', mint)),
      ]),
      if (complete) Padding(padding: EdgeInsets.only(top: 15), child: Text('🎉 Great work! Session completed.', textAlign: TextAlign.center, style: TextStyle(color: mint, fontWeight: FontWeight.w700))),
    ]);
  }

  Widget _stat(IconData icon, String value, String label, Color color) => Container(
    padding: EdgeInsets.all(17), decoration: BoxDecoration(gradient: LinearGradient(colors: [adaptiveSurface(0xFF1A2941, 0xFFF0F2F8), adaptiveSurface(0xFF121D30, 0xFFFFFFFF)]), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withValues(alpha: .06))),
    child: Row(children: [
      Icon(icon, color: color, size: 24), SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(color: muted, fontSize: 10)),
      ])),
    ]),
  );

  Widget _appsPage() => RefreshIndicator(
    onRefresh: () async { await _loadApps(); await _checkAccessibility(); },
    child: ListView(padding: EdgeInsets.fromLTRB(22, 22, 22, 28), children: [
      Text('Your focus list', style: TextStyle(fontSize: 29, letterSpacing: -.6, fontWeight: FontWeight.w900)),
      SizedBox(height: 8),
      Text('Choose the apps you want to keep out of your way during a session.', style: TextStyle(color: muted, fontSize: 13, height: 1.55)),
      SizedBox(height: 17),
      Container(padding: EdgeInsets.all(14), decoration: BoxDecoration(
        color: purple.withValues(alpha: .12), borderRadius: BorderRadius.circular(15),
        border: Border.all(color: purple.withValues(alpha: .25))),
        child: Text('Android will ask you to enable Focus Lock in Accessibility settings. This permission is used to detect when a selected app opens and show the blocking screen.', style: TextStyle(color: appIsDark ? Color(0xFFC8C2FF) : Color(0xFF51459A), fontSize: 11, height: 1.5))),
      SizedBox(height: 12),
      Row(children: [
        Text('${chosen.length} selected', style: TextStyle(color: mint, fontWeight: FontWeight.w700)),
        Spacer(), TextButton(onPressed: () { setState(() => chosen.clear()); _saveChosen(); }, child: Text('Clear all')),
      ]),
      if (loadingApps) Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator()))
      else if (apps.isEmpty) Padding(padding: EdgeInsets.all(24), child: Text('Installed apps list Android device par hi dikhegi.', textAlign: TextAlign.center, style: TextStyle(color: muted)))
      else ...apps.map((app) {
        final checked = chosen.contains(app.packageName);
        return Container(margin: EdgeInsets.only(bottom: 8), decoration: BoxDecoration(
          color: panel, borderRadius: BorderRadius.circular(15),
          border: Border.all(color: checked ? purple.withValues(alpha: .7) : Colors.white.withValues(alpha: .04))),
          child: CheckboxListTile(
            value: checked,
            onChanged: (v) { setState(() { if (v == true) { chosen.add(app.packageName); } else { chosen.remove(app.packageName); } }); _saveChosen(); },
            activeColor: purple,
            secondary: CircleAvatar(backgroundColor: adaptiveSurface(0xFF293854, 0xFFE9ECF4), child: Icon(Icons.android_rounded, color: mint)),
            title: Text(app.name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: Text(app.packageName, style: TextStyle(color: muted, fontSize: 10)),
            controlAffinity: ListTileControlAffinity.trailing,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          ));
      }),
    ]),
  );

  int _currentStreak() {
    final completedDays = focusHistory.map((record) =>
      DateTime(record.date.year, record.date.month, record.date.day)
    ).toSet();
    var cursor = DateTime.now();
    final today = DateTime(cursor.year, cursor.month, cursor.day);
    if (!completedDays.contains(today)) {
      cursor = today.subtract(Duration(days: 1));
    } else {
      cursor = today;
    }
    var streak = 0;
    while (completedDays.contains(DateTime(cursor.year, cursor.month, cursor.day))) {
      streak++;
      cursor = cursor.subtract(Duration(days: 1));
    }
    return streak;
  }

  Future<void> _showDailyGoalDialog() async {
    final controller = TextEditingController(text: dailyGoalMinutes.toString());
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Daily focus goal'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Minutes per day',
            hintText: '15 to 600 minutes',
            suffixText: 'min',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('Cancel')),
          FilledButton(
            onPressed: () {
              final goal = int.tryParse(controller.text.trim());
              if (goal == null || goal < 15 || goal > 600) {
                _message('Daily goal 15 se 600 minutes ke beech rakhein.');
                return;
              }
              Navigator.pop(dialogContext, goal);
            },
            child: Text('Save goal'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    setState(() => dailyGoalMinutes = value);
    final p = await SharedPreferences.getInstance();
    await p.setInt('dailyGoalMinutes', value);
  }

  int _minutesForDay(DateTime day) {
    return focusHistory.where((record) =>
      record.date.year == day.year &&
      record.date.month == day.month &&
      record.date.day == day.day
    ).fold<int>(0, (sum, record) => sum + record.minutes);
  }

  Widget _progressPage() {
    final today = DateTime.now();
    final week = List.generate(7, (index) =>
      DateTime(today.year, today.month, today.day - (6 - index)));
    final weekMinutes = week.fold<int>(0, (sum, day) => sum + _minutesForDay(day));
    final bestDay = week.fold<int>(0, (best, day) =>
      _minutesForDay(day) > best ? _minutesForDay(day) : best);
    final maxBar = bestDay == 0 ? 1 : bestDay;
    const weekdayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return ListView(padding: EdgeInsets.fromLTRB(22, 22, 22, 30), children: [
      Text('Your progress', style: TextStyle(fontSize: 29, letterSpacing: -.6, fontWeight: FontWeight.w900)),
      SizedBox(height: 8),
      Text('Small focused steps add up to big results.', style: TextStyle(color: muted)),
      SizedBox(height: 22),
      Row(children: [
        Expanded(child: _stat(Icons.timer_rounded, '${(totalFocusMinutes / 60).floor()}h ${totalFocusMinutes % 60}m', 'Total focus time', mint)),
        SizedBox(width: 10),
        Expanded(child: _stat(Icons.check_circle_rounded, sessions.toString(), 'Sessions done', purple)),
      ]),
      SizedBox(height: 12),
      Row(children: [
        Expanded(child: _stat(Icons.local_fire_department_rounded, _currentStreak().toString(), 'Day streak', Color(0xFFFFB45E))),
        SizedBox(width: 10),
        Expanded(child: _stat(Icons.apps_rounded, chosen.length.toString(), 'Apps selected', purple)),
      ]),
      SizedBox(height: 22),
      Container(padding: EdgeInsets.all(18), decoration: BoxDecoration(
        color: panel, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .07))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('DAILY FOCUS GOAL', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.w800))),
            TextButton.icon(onPressed: _showDailyGoalDialog, icon: Icon(Icons.edit_rounded, size: 14), label: Text('Edit')),
          ]),
          SizedBox(height: 5),
          Text('${_minutesForDay(DateTime.now())} / $dailyGoalMinutes min', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
            value: (_minutesForDay(DateTime.now()) / dailyGoalMinutes).clamp(0.0, 1.0),
            minHeight: 10, backgroundColor: Colors.white.withValues(alpha: .08),
            valueColor: AlwaysStoppedAnimation(mint))),
          SizedBox(height: 8),
          Text(_minutesForDay(DateTime.now()) >= dailyGoalMinutes
            ? 'Daily goal completed. Amazing work!'
            : '${dailyGoalMinutes - _minutesForDay(DateTime.now())} minutes left to reach your goal.',
            style: TextStyle(color: muted, fontSize: 11)),
        ])),
      SizedBox(height: 22),
      Container(padding: EdgeInsets.all(19), decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [adaptiveSurface(0xFF1B2942, 0xFFF0F2F8), adaptiveSurface(0xFF121C2E, 0xFFFFFFFF)]),
        borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white.withValues(alpha: .07))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('LAST 7 DAYS', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.7, fontWeight: FontWeight.w800)),
          SizedBox(height: 8),
          Text('$weekMinutes minutes', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
          SizedBox(height: 20),
          SizedBox(height: 132, child: Row(crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(7, (index) {
              final day = week[index];
              final value = _minutesForDay(day);
              final height = value == 0 ? 5.0 : 12.0 + 82.0 * value / maxBar;
              return Expanded(child: Padding(padding: EdgeInsets.symmetric(horizontal: 4),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (value > 0) Text('$value', style: TextStyle(color: muted, fontSize: 9)),
                  SizedBox(height: 5),
                  AnimatedContainer(duration: Duration(milliseconds: 350),
                    height: height, decoration: BoxDecoration(
                      color: value == 0 ? Colors.white.withValues(alpha: .08) : purple,
                      borderRadius: BorderRadius.circular(8))),
                  SizedBox(height: 8),
                  Text(weekdayLabels[day.weekday - 1], style: TextStyle(color: muted, fontSize: 10)),
                ])));
            }))),
          SizedBox(height: 12),
          Text('Best day: $bestDay min', style: TextStyle(color: mint, fontSize: 11, fontWeight: FontWeight.w700)),
        ])),
      SizedBox(height: 20),
      Container(padding: EdgeInsets.all(19), decoration: BoxDecoration(
        color: panel, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .06))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.history_rounded, color: mint, size: 20),
            SizedBox(width: 9),
            Text('Recent focus sessions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
          SizedBox(height: 12),
          if (focusHistory.isEmpty)
            Text('Your completed sessions will appear here.', style: TextStyle(color: muted, fontSize: 12))
          else
            ...focusHistory.reversed.take(8).map((record) => Padding(
              padding: EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                Icon(Icons.check_circle_rounded, color: mint, size: 17),
                SizedBox(width: 10),
                Expanded(child: Text('${record.date.day.toString().padLeft(2, '0')}/${record.date.month.toString().padLeft(2, '0')}/${record.date.year}', style: TextStyle(color: muted, fontSize: 12))),
                Text('${record.minutes} min', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
              ]))),
        ])),
      SizedBox(height: 16),
      Container(padding: EdgeInsets.all(18), decoration: BoxDecoration(
        gradient: LinearGradient(colors: [adaptiveSurface(0xFF1B2942, 0xFFF0F2F8), adaptiveSurface(0xFF121C2E, 0xFFFFFFFF)]),
        borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          Icon(Icons.auto_awesome_rounded, color: mint, size: 24),
          SizedBox(width: 12),
          Expanded(child: Text('Consistency is your superpower. Keep showing up for your goals.', style: TextStyle(fontWeight: FontWeight.w700, height: 1.4, fontSize: 12))),
        ])),
    ]);
  }
  Future<void> _resetFocusData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Reset focus data?'),
        content: Text('This will permanently clear your completed sessions, total focus time and streak history on this device. Your selected apps and daily goal will stay unchanged.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Color(0xFFE45D6A)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Reset data'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final p = await SharedPreferences.getInstance();
    await p.remove('sessions');
    await p.remove('totalFocusMinutes');
    await p.remove('focusHistory');
    if (!mounted) return;
    setState(() {
      sessions = 0;
      totalFocusMinutes = 0;
      focusHistory.clear();
    });
    _message('Focus history reset ho gayi.');
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color color = purple,
    Widget? trailing,
  }) => Container(
    margin: EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: Colors.white.withValues(alpha: .055)),
    ),
    child: ListTile(
      onTap: onTap,
      contentPadding: EdgeInsets.symmetric(horizontal: 15, vertical: 5),
      leading: Container(
        width: 42, height: 42,
        decoration: BoxDecoration(color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(13)),
        child: Icon(icon, color: color, size: 21),
      ),
      title: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
      subtitle: Padding(padding: EdgeInsets.only(top: 3), child: Text(subtitle, style: TextStyle(color: muted, fontSize: 10))),
      trailing: trailing ?? Icon(Icons.chevron_right_rounded, color: muted),
    ),
  );

  Future<void> _signOut() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      _message('Sign out nahi ho paya. Dobara try karo.');
    }
  }

  Widget _settingsPage() => ListView(
    padding: EdgeInsets.fromLTRB(22, 22, 22, 30),
    children: [
      Text('Settings', style: TextStyle(fontSize: 29, letterSpacing: -.6, fontWeight: FontWeight.w900)),
      SizedBox(height: 7),
      Text('Make AntiBlocker work the way you focus.', style: TextStyle(color: muted, fontSize: 13)),
      SizedBox(height: 22),
      Container(
        padding: EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [adaptiveSurface(0xFF26365A, 0xFFEAF0FF), adaptiveSurface(0xFF171F3A, 0xFFF4F6FC), adaptiveSurface(0xFF24204B, 0xFFEDEBFF)]),
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: purple.withValues(alpha: .25)),
        ),
        child: Row(children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: purple.withValues(alpha: .2), borderRadius: BorderRadius.circular(15)),
            child: Icon(Icons.shield_rounded, color: mint, size: 27),
          ),
          SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ANTIBLOCKER', style: TextStyle(fontSize: 12, letterSpacing: 1.7, fontWeight: FontWeight.w900)),
            SizedBox(height: 4),
            Text('Your focus space, your rules.', style: TextStyle(color: muted, fontSize: 11)),
          ])),
          Text('v1.0', style: TextStyle(color: mint, fontSize: 11, fontWeight: FontWeight.w800)),
        ]),
      ),
      SizedBox(height: 24),
      _settingsTile(
        icon: appIsDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
        title: 'App appearance',
        subtitle: appIsDark ? 'Night mode — pure black interface' : 'Day mode — clean white interface',
        onTap: widget.onThemeChanged,
        color: appIsDark ? purple : Color(0xFF2878D0),
        trailing: Switch(
          value: appIsDark,
          onChanged: (_) => widget.onThemeChanged(),
          activeColor: purple,
        ),
      ),
      Padding(padding: EdgeInsets.only(bottom: 11), child: Text('FOCUS PREFERENCES', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.6, fontWeight: FontWeight.w800))),
      _settingsTile(
        icon: Icons.flag_rounded,
        title: 'Daily focus goal',
        subtitle: '$dailyGoalMinutes minutes per day',
        onTap: _showDailyGoalDialog,
        color: mint,
      ),
      _settingsTile(
        icon: Icons.apps_rounded,
        title: 'Blocked apps',
        subtitle: '${chosen.length} apps selected for focus sessions',
        onTap: () => setState(() => tab = 1),
      ),
      _settingsTile(
        icon: Icons.security_rounded,
        title: 'Accessibility permission',
        subtitle: accessibilityEnabled ? 'Enabled — app blocking can run' : 'Not enabled — required for app blocking',
        onTap: _openAccessibilitySettings,
        color: accessibilityEnabled ? mint : Color(0xFFFFC078),
        trailing: Icon(accessibilityEnabled ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
          color: accessibilityEnabled ? mint : Color(0xFFFFC078)),
      ),
      SizedBox(height: 17),
      Padding(padding: EdgeInsets.only(bottom: 11), child: Text('DATA & PRIVACY', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.6, fontWeight: FontWeight.w800))),
      _settingsTile(
        icon: Icons.delete_sweep_rounded,
        title: 'Reset focus history',
        subtitle: 'Clear completed sessions and total focus time',
        onTap: _resetFocusData,
        color: Color(0xFFFF8A8A),
      ),
      SizedBox(height: 17),
      Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(17), border: Border.all(color: Colors.white.withValues(alpha: .05))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.cloud_off_rounded, color: muted, size: 20),
          SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Stored on this device', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            SizedBox(height: 5),
            Text('Your focus settings and history are currently stored on this device. Cloud sync will be added in a later milestone.', style: TextStyle(color: muted, fontSize: 10, height: 1.5)),
          ])),
        ]),
      ),
      _settingsTile(
        icon: Icons.logout_rounded,
        title: 'Sign out',
        subtitle: 'Sign out from this AntiBlocker account',
        onTap: _signOut,
        color: Color(0xFFFF8A8A),
      ),
      SizedBox(height: 20),
      Center(child: Text('Made for better focus  •  AntiBlocker', style: TextStyle(color: muted, fontSize: 10))),
    ],
  );

}
