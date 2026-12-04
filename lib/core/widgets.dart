import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'services.dart';
import 'theme.dart';

/// Pack image (bundled, downloaded or decrypted). Decoded at display size to save memory on low-end phones.
class PackImage extends ConsumerWidget {
  final String book;
  final String? name; // image name from content ("cousin")
  final double size;
  final bool wide;
  const PackImage(this.book, this.name, {super.key, this.size = 140, this.wide = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    final path = name == null ? null : s.packs.imagePath(book, name!);
    if (path == null) return const SizedBox.shrink();
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final w = wide ? size * 1.6 : size;
    return FutureBuilder<Uint8List?>(
      future: s.packs.readFile(book, path, s.license.contentKey),
      builder: (context, snap) {
        if (snap.data == null) return SizedBox(width: w, height: size);
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(snap.data!,
              width: w, height: size, fit: BoxFit.contain, cacheWidth: (w * dpr).round(), gaplessPlayback: true, excludeFromSemantics: true),
        );
      },
    );
  }
}

/// Stamp / icon from the common pack (stamps/stamp-nile.webp, icons/game-race.webp).
class CommonImage extends ConsumerWidget {
  final String path;
  final double size;
  final double opacity;
  const CommonImage(this.path, {super.key, this.size = 48, this.opacity = 1});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider);
    return FutureBuilder<Uint8List?>(
      future: s.packs.readCommon(path),
      builder: (c, snap) => snap.data == null
          ? SizedBox(width: size, height: size)
          : Opacity(
              opacity: opacity,
              child: Image.memory(snap.data!,
                  width: size, height: size, cacheWidth: (size * MediaQuery.of(c).devicePixelRatio).round(), excludeFromSemantics: true)),
    );
  }
}

class HearButton extends ConsumerWidget {
  final String book;
  final String? path;
  final bool big;
  const HearButton(this.book, this.path, {super.key, this.big = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (path == null) return const SizedBox.shrink();
    final s = ref.watch(servicesProvider);
    final d = big ? 72.0 : 48.0;
    return Semantics(
      button: true,
      label: 'استمع',
      child: SizedBox(
        width: d,
        height: d,
        child: IconButton.filled(onPressed: () => s.audio.play(book, path), icon: Icon(Icons.volume_up_rounded, size: big ? 36 : 24), tooltip: 'استمع'),
      ),
    );
  }
}

class Stars extends StatelessWidget {
  final int n;
  final double size;
  const Stars(this.n, {super.key, this.size = 28});
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$n من 3 نجوم',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 3; i++) Icon(Icons.star_rounded, size: size, color: i <= n ? context.c.reward : context.c.surface3),
        ]),
      );
}

/// "قيد مراجعة الأساتذة" — shown on journey facts and pronunciation tips until a teacher signs off.
class DraftFlag extends StatelessWidget {
  final String text;
  const DraftFlag({super.key, this.text = 'قيد مراجعة الأساتذة'});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(color: context.c.rewardC, borderRadius: BorderRadius.circular(99), border: Border.all(color: context.c.reward)),
        child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.c.onRewardC)),
      );
}

/// Prominent credit block (same text as the web footer).
class CreditBlock extends ConsumerWidget {
  const CreditBlock({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider).strings;
    return Semantics(
      button: true,
      label: '${s.creditLabel} ${s.creditName}',
      child: InkWell(
        onTap: () => launchUrl(Uri.parse(s.creditUrl), mode: LaunchMode.externalApplication),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(color: context.c.primaryC, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(s.creditLabel, style: TextStyle(color: context.c.onPrimaryC)),
            const SizedBox(width: 8),
            Text(s.creditName,
                textDirection: TextDirection.ltr,
                style: TextStyle(fontFamily: 'Andika', fontWeight: FontWeight.w700, fontSize: 18, color: context.c.onPrimaryC)),
          ]),
        ),
      ),
    );
  }
}

/// WhatsApp support (number from the web config).
class SupportBlock extends ConsumerWidget {
  const SupportBlock({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(servicesProvider).strings;
    if (s.supportWa.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: '${s.s('MC_SUPPORT_PROMPT')} '),
            TextSpan(text: s.supportDisplay, style: const TextStyle(fontFamily: 'Andika', fontWeight: FontWeight.w700)),
          ])),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => launchUrl(Uri.parse('https://wa.me/${s.supportWa}'), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.chat_rounded),
            label: const Text('واتساب'),
            style: FilledButton.styleFrom(backgroundColor: context.c.success),
          ),
        ]),
      ),
    );
  }
}

Future<bool> confirmDialog(BuildContext context, String title, String body, {String yes = 'نعم', String no = 'لا'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(no)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;
