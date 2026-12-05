import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Logo DompetKu (latar transparan) di atas kotak berwarna lembut.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppPalette.light.primarySoft,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Image.asset('assets/icon/app_icon_foreground.png',
          fit: BoxFit.contain, semanticLabel: 'Logo DompetKu'),
    );
  }
}

class _Slide {
  const _Slide(this.title, this.body, [this.icon]);
  final String title;
  final String body;

  /// null = tampilkan logo.
  final IconData? icon;
}

const _slides = [
  _Slide(
    'Selamat datang di DompetKu',
    'Catat pemasukan dan pengeluaran harian dalam hitungan detik, '
        'lalu lihat ke mana saja uangmu pergi setiap bulan.',
  ),
  _Slide(
    'Kendalikan anggaran',
    'Atur batas per kategori dan dapatkan peringatan sebelum anggaran '
        'habis atau pengeluaran melebihi pemasukan.',
    Icons.savings_outlined,
  ),
  _Slide(
    'Otomatis & rapi',
    'Transaksi berulang tercatat sendiri. Ekspor laporan PDF atau CSV '
        'kapan saja untuk arsip pribadimu.',
    Icons.auto_graph_rounded,
  ),
  _Slide(
    'Aman di akunmu',
    'Masuk dengan akun DompetKu agar data tersimpan di cloud dan tetap '
        'ada saat kamu ganti perangkat.',
    Icons.cloud_done_outlined,
  ),
];

/// Intro slider yang tampil sekali saat aplikasi pertama kali dibuka.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _controller = PageController();
  var _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _last => _page == _slides.length - 1;

  void _next() {
    if (_last) {
      widget.onDone();
    } else {
      _controller.nextPage(
          duration: const Duration(milliseconds: 320), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 12, 0),
              child: AnimatedOpacity(
                opacity: _last ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: TextButton(
                  onPressed: _last ? null : widget.onDone,
                  child: Text('Lewati',
                      style: TextStyle(color: AppColors.textMuted)),
                ),
              ),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => _SlideView(_slides[i]),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _slides.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _page ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _page ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: FilledButton(
              onPressed: _next,
              child: Text(_last ? 'Mulai' : 'Lanjut'),
            ),
          ),
        ]),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView(this.slide);
  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (slide.icon == null)
              const AppLogo(size: 140)
            else
              Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(40),
                ),
                child: Icon(slide.icon, size: 64, color: AppColors.primary),
              ),
            const SizedBox(height: 36),
            Text(slide.title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Text(slide.body,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14.5, height: 1.5, color: AppColors.textMuted)),
          ]),
        ),
      ),
    );
  }
}
