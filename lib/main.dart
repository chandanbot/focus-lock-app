import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FocusLockApp());
}

const bg = Color(0xFF0B1424), panel = Color(0xFF17243A);
const purple = Color(0xFF7865F6), mint = Color(0xFF42D6B0), muted = Color(0xFF8290A5);

class FocusLockApp extends StatelessWidget {
  const FocusLockApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Focus Lock', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(seedColor: purple, brightness: Brightness.dark)),
    home: const FocusHome(),
  );
}

class FocusHome extends StatefulWidget {
  const FocusHome({super.key});
  @override
  State<FocusHome> createState() => _FocusHomeState();
}

class _FocusHomeState extends State<FocusHome> {
  int tab = 0, minutes = 25, remaining = 0, sessions = 0;
  bool running = false, complete = false;
  Timer? ticker;
  Set<String> chosen = {};
  final apps = const [
    ('Instagram', 'Social media', Icons.camera_alt_rounded, Color(0xFFE76B9B)),
    ('Facebook', 'Social media', Icons.facebook_rounded, Color(0xFF5B8DEF)),
    ('YouTube', 'Video & entertainment', Icons.play_circle_fill_rounded, Color(0xFFFF6565)),
    ('WhatsApp', 'Messaging', Icons.chat_rounded, Color(0xFF42C99A)),
    ('Snapchat', 'Social media', Icons.photo_camera_rounded, Color(0xFFFFD85A)),
    ('Chrome', 'Web browser', Icons.language_rounded, Color(0xFF62A5F5)),
    ('Games', 'Entertainment', Icons.sports_esports_rounded, Color(0xFFB18BFF)),
  ];

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        sessions = p.getInt('sessions') ?? 0;
        chosen = (p.getStringList('chosen') ?? []).toSet();
      });
    });
  }

  Future<void> saveChosen() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList('chosen', chosen.toList());
  }

  void message(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  void start() {
    if (chosen.isEmpty) { message('Pehle Apps tab mein apps select karo.'); setState(() => tab = 1); return; }
    setState(() { remaining = minutes * 60; running = true; complete = false; tab = 0; });
    tick();
  }

  void tick() {
    ticker?.cancel();
    ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (remaining <= 1) {
        t.cancel();
        setState(() { remaining = 0; running = false; complete = true; sessions++; });
        SharedPreferences.getInstance().then((p) => p.setInt('sessions', sessions));
        message('Focus session complete! Shabash 🎉');
      } else { setState(() => remaining--); }
    });
  }

  void pause() { ticker?.cancel(); setState(() => running = false); }
  void resume() { if (remaining > 0) { setState(() => running = true); tick(); } }
  void end() { ticker?.cancel(); setState(() { running = false; remaining = 0; complete = false; }); }

  String get clock {
    final n = (running || remaining > 0) ? remaining : minutes * 60;
    final mm = (n ~/ 60).toString().padLeft(2, '0');
    final ss = (n % 60).toString().padLeft(2, '0');
    return mm + ':' + ss;
  }

  @override
  void dispose() { ticker?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: tab == 1 ? appPage() : tab == 2 ? progressPage() : homePage()),
    bottomNavigationBar: NavigationBar(
      backgroundColor: const Color(0xFF111D30), indicatorColor: purple.withOpacity(.2),
      selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'Focus'),
        NavigationDestination(icon: Icon(Icons.apps_rounded), label: 'Apps'),
        NavigationDestination(icon: Icon(Icons.insights_rounded), label: 'Progress'),
      ],
    ),
  );

  Widget header() => Row(children: [
    Container(width: 43, height: 43, decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [purple, Color(0xFF9C75FF)]),
      borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.lock_clock_rounded)),
    const SizedBox(width: 12),
    const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('FOCUS LOCK', style: TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w800)),
      Text('Make time count', style: TextStyle(color: muted, fontSize: 12)),
    ]),
    const Spacer(),
    IconButton(onPressed: () => message('Settings coming soon.'), icon: const Icon(Icons.tune_rounded, color: muted)),
  ]);

  Widget homePage() {
    final progress = (running || remaining > 0) ? 1 - remaining / (minutes * 60) : 0.0;
    return ListView(padding: const EdgeInsets.fromLTRB(22, 18, 22, 28), children: [
      header(), const SizedBox(height: 30),
      const Text('Hey, ready to focus?', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800)),
      const SizedBox(height: 7),
      const Text('One session at a time. You’ve got this.', style: TextStyle(color: muted)),
      const SizedBox(height: 25),
      Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(
        color: panel, borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withOpacity(.06))),
        child: Column(children: [
          Row(children: [
            const Text('FOCUS SESSION', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.7, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(running ? 'IN PROGRESS' : 'YOUR TIME', style: const TextStyle(color: mint, fontSize: 10, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 24),
          SizedBox(width: 205, height: 205, child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(child: CircularProgressIndicator(value: progress, strokeWidth: 8,
              strokeCap: StrokeCap.round, backgroundColor: Colors.white.withOpacity(.07),
              valueColor: const AlwaysStoppedAnimation(purple))),
            Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('TIME TO FOCUS', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.5)),
              const SizedBox(height: 7),
              Text(clock, style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800)),
              Text(running ? 'Stay in the zone' : 'minutes', style: const TextStyle(color: muted, fontSize: 12)),
            ]),
          ])),
          const SizedBox(height: 22),
          if (!running && remaining == 0) ...[
            const Text('Choose your focus duration', style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [15, 25, 45, 60].map((v) => ChoiceChip(
              label: Text(v.toString() + ' min'), selected: minutes == v,
              onSelected: (_) => setState(() => minutes = v),
              selectedColor: purple, backgroundColor: const Color(0xFF24334D),
              side: BorderSide.none)).toList()),
          ],
          const SizedBox(height: 20),
          if (running) Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: pause, icon: const Icon(Icons.pause), label: const Text('Pause'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton.icon(onPressed: end, icon: const Icon(Icons.stop), label: const Text('End'))),
          ]) else if (remaining > 0) Row(children: [
            Expanded(child: FilledButton.icon(onPressed: resume, icon: const Icon(Icons.play_arrow), label: const Text('Resume'), style: FilledButton.styleFrom(backgroundColor: purple))),
            const SizedBox(width: 10), Expanded(child: OutlinedButton(onPressed: end, child: const Text('End'))),
          ]) else SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: start, icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start focusing', style: TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(backgroundColor: purple, padding: const EdgeInsets.symmetric(vertical: 16)))),
        ]),
      ),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: stat(Icons.apps_rounded, chosen.length.toString(), 'Apps selected', purple)),
        const SizedBox(width: 12),
        Expanded(child: stat(Icons.local_fire_department_rounded, sessions.toString(), 'Sessions done', mint)),
      ]),
      const SizedBox(height: 18),
      Container(padding: const EdgeInsets.all(17), decoration: BoxDecoration(color: const Color(0xFF1B2D43), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          const Icon(Icons.shield_moon_rounded, color: mint, size: 27), const SizedBox(width: 13),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Your distractions, on your terms', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            SizedBox(height: 4), Text('Choose the apps you want to stay away from.', style: TextStyle(color: muted, fontSize: 11)),
          ])),
          IconButton(onPressed: () => setState(() => tab = 1), icon: const Icon(Icons.arrow_forward_rounded, color: mint)),
        ])),
      if (complete) const Padding(padding: EdgeInsets.only(top: 15), child: Text('🎉 Great work! Session completed.', textAlign: TextAlign.center, style: TextStyle(color: mint, fontWeight: FontWeight.w700))),
    ]);
  }

  Widget stat(IconData icon, String value, String label, Color color) => Container(
    padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
    child: Row(children: [
      Icon(icon, color: color, size: 24), const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(color: muted, fontSize: 10)),
      ])),
    ]),
  );

  Widget appPage() => ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 28), children: [
    const Text('Choose your distractions', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
    const SizedBox(height: 7),
    const Text('Select apps you want Focus Lock to restrict during a session.', style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
    const SizedBox(height: 20),
    Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: purple.withOpacity(.12), borderRadius: BorderRadius.circular(15), border: Border.all(color: purple.withOpacity(.25))),
      child: const Text('Prototype list: real installed-app detection and blocking permissions will be connected in the Android phase.', style: TextStyle(color: Color(0xFFC8C2FF), fontSize: 11, height: 1.5))),
    const SizedBox(height: 14),
    Row(children: [
      Text(chosen.length.toString() + ' selected', style: const TextStyle(color: mint, fontWeight: FontWeight.w700)),
      const Spacer(), TextButton(onPressed: () { setState(() => chosen.clear()); saveChosen(); }, child: const Text('Clear all')),
    ]),
    ...apps.map((a) {
      final checked = chosen.contains(a.$1);
      return Container(margin: const EdgeInsets.only(bottom: 9), decoration: BoxDecoration(
        color: panel, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: checked ? purple.withOpacity(.7) : Colors.white.withOpacity(.04))),
        child: CheckboxListTile(
          value: checked,
          onChanged: (v) { setState(() { if (v == true) { chosen.add(a.$1); } else { chosen.remove(a.$1); } }); saveChosen(); },
          activeColor: purple, secondary: Container(width: 42, height: 42,
            decoration: BoxDecoration(color: a.$4.withOpacity(.14), borderRadius: BorderRadius.circular(12)),
            child: Icon(a.$3, color: a.$4)),
          title: Text(a.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          subtitle: Text(a.$2, style: const TextStyle(color: muted, fontSize: 11)),
          controlAffinity: ListTileControlAffinity.trailing,
          contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
        ));
    }),
  ]);

  Widget progressPage() => ListView(padding: const EdgeInsets.all(22), children: [
    const Text('Your progress', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
    const SizedBox(height: 8), const Text('Small focused steps add up.', style: TextStyle(color: muted)),
    const SizedBox(height: 22),
    stat(Icons.check_circle_rounded, sessions.toString(), 'Completed focus sessions', mint),
    const SizedBox(height: 12), stat(Icons.apps_rounded, chosen.length.toString(), 'Apps in your focus list', purple),
    const SizedBox(height: 20),
    Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
      child: const Text('Session history and daily focus statistics will appear here in a future update.', style: TextStyle(color: muted, height: 1.5))),
  ]);
}
