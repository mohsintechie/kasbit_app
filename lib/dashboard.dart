import 'package:flutter/material.dart';
import 'api.dart';
import 'login.dart';
import 'theme.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  static const _tiles = [
    (Icons.fact_check_outlined, 'Attendance'),
    (Icons.school_outlined, 'Transcript'),
    (Icons.menu_book_outlined, 'Current Courses'),
    (Icons.calendar_month_outlined, 'Timetable'),
    (Icons.campaign_outlined, 'Notices'),
    (Icons.person_outline, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: FutureBuilder<Student>(
          future: Api.currentStudent(),
          builder: (context, snap) {
            final s = snap.data;
            return SingleChildScrollView(
              child: Column(children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 56, 12, 28),
                  decoration: const BoxDecoration(
                      gradient: heroGradient,
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(28))),
                  child: Row(children: [
                    CircleAvatar(
                        radius: 30,
                        backgroundColor: gold,
                        child: Text(
                            (s?.name.isNotEmpty ?? false) ? s!.name[0] : '',
                            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: navy))),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s?.name ?? '',
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                        Text(s == null ? '' : '${s.id}  •  ${s.semester}',
                            style: const TextStyle(color: Color(0xFFB8C3D9))),
                        Text(s?.program ?? '', style: const TextStyle(color: Color(0xFFB8C3D9))),
                      ]),
                    ),
                    PopupMenuButton<String>(
                      iconColor: Colors.white,
                      onSelected: (_) async {
                        await Api.logout();
                        if (!context.mounted) return;
                        Navigator.pushReplacement(
                            context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                      },
                      itemBuilder: (_) => const [PopupMenuItem(value: 'out', child: Text('Sign out'))],
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Row(children: const [
                    _Stat('Attendance', '87%'),
                    SizedBox(width: 12),
                    _Stat('CGPA', '3.42'),
                    SizedBox(width: 12),
                    _Stat('Courses', '6'),
                  ]),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Sample data until the API is connected',
                      style: TextStyle(fontSize: 12, color: muted)),
                ),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  mainAxisSpacing: 18,
                  children: [
                    for (final t in _tiles)
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text('${t.$2} is coming soon'))),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(color: navy2, width: 1.5)),
                            child: Icon(t.$1, size: 30, color: orange),
                          ),
                          const SizedBox(height: 8),
                          Text(t.$2,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13, color: ink, fontWeight: FontWeight.w500)),
                        ]),
                      ),
                  ],
                ),
              ]),
            );
          },
        ),
      );
}

class _Stat extends StatelessWidget {
  final String label, value;
  const _Stat(this.label, this.value);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: navy)),
            Text(label, style: const TextStyle(fontSize: 12, color: muted)),
          ]),
        ),
      );
}
