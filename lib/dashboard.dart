import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'api.dart';
import 'login.dart';
import 'theme.dart';
import 'tile_icons.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardState();
}

class _DashboardState extends State<DashboardScreen> {
  late Future<List<PageTile>> _pages = Api.pages();

  Future<void> _refresh() async {
    final f = Api.pages();
    setState(() => _pages = f);
    try {
      await f;
    } catch (_) {}
  }

  void _toLogin([String? notice]) {
    Navigator.pushAndRemoveUntil(
        context, MaterialPageRoute(builder: (_) => LoginScreen(notice: notice)), (route) => false);
  }

  Future<void> _signOut() async {
    await Api.logout();
    if (mounted) _toLogin();
  }

  @override
  Widget build(BuildContext context) {
    final s = Api.student;
    final name = (s != null && s.name.isNotEmpty) ? s.name : 'Student';
    final line = [s?.id ?? '', s?.semester ?? ''].where((e) => e.isNotEmpty).join('  \u2022  ');
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 8, 28),
              decoration: const BoxDecoration(
                  gradient: heroGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(28))),
              child: Column(children: [
                Row(children: [
                  Container(
                      width: 44,
                      height: 44,
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: Image.asset('assets/logo.png')),
                  const SizedBox(width: 12),
                  const Expanded(
                      child: Text('KASBIT Student Portal',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700))),
                  PopupMenuButton<String>(
                    iconColor: Colors.white,
                    onSelected: (_) => _signOut(),
                    itemBuilder: (_) => const [PopupMenuItem(value: 'out', child: Text('Sign out'))],
                  ),
                ]),
                const SizedBox(height: 22),
                Row(children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: gold,
                    child: ClipOval(
                      child: SizedBox(
                        width: 64,
                        height: 64,
                        child: Stack(fit: StackFit.expand, children: [
                          Center(
                              child: Text(name[0].toUpperCase(),
                                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: navy))),
                          Image.network(Api.photoUrl(),
                              headers: Api.authHeaders,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                      if (line.isNotEmpty) Text(line, style: const TextStyle(color: Color(0xFFB8C3D9))),
                      if ((s?.program ?? '').isNotEmpty)
                        Text(s!.program, style: const TextStyle(color: Color(0xFFB8C3D9))),
                    ]),
                  ),
                ]),
              ]),
            ),
            FutureBuilder<List<PageTile>>(
              future: _pages,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  final e = snap.error;
                  if (e is ApiException && e.unauthorized) {
                    WidgetsBinding.instance.addPostFrameCallback((_) => _toLogin(e.message));
                    return const SizedBox(height: 200);
                  }
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(children: [
                      Text(e.toString(), textAlign: TextAlign.center, style: const TextStyle(color: muted)),
                      const SizedBox(height: 16),
                      FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: navy),
                          onPressed: _refresh,
                          child: const Text('Try again')),
                    ]),
                  );
                }
                final tiles = snap.data ?? <PageTile>[];
                if (tiles.isEmpty) {
                  return const Padding(
                      padding: EdgeInsets.all(32), child: Text('No services are available right now.', style: TextStyle(color: muted)));
                }
                return GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  mainAxisSpacing: 18,
                  childAspectRatio: 0.85,
                  children: [for (final t in tiles) _Tile(t)],
                );
              },
            ),
          ]),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final PageTile tile;
  const _Tile(this.tile);

  @override
  Widget build(BuildContext context) {
    final svg = tileSvgs[tile.key];
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComingSoonScreen(title: tile.title))),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
              color: Colors.white, shape: BoxShape.circle, border: Border.all(color: navy2, width: 1.5)),
          child: Center(
              child: svg != null
                  ? SvgPicture.string(svg, width: 44, height: 44)
                  : const Icon(Icons.apps, color: orange, size: 30)),
        ),
        const SizedBox(height: 8),
        Text(tile.title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: ink, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

/// Placeholder until each page's screen is built.
class ComingSoonScreen extends StatelessWidget {
  final String title;
  const ComingSoonScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(title), backgroundColor: navy, foregroundColor: Colors.white),
        body: Center(
            child: Text('$title is coming soon', style: const TextStyle(fontSize: 16, color: muted))),
      );
}
