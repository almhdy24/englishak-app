import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'feedback.dart';
import 'strings.dart';

enum HudhudPose { welcome, listen, hint, cheer, done }

class Hudhud extends ConsumerWidget {
  final HudhudPose pose;
  final bool message;
  const Hudhud(this.pose, {this.message = true, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(feedbackProvider).enabled(FeedbackSetting.reduceHints)) {
      return const SizedBox.shrink();
    }
    final art = Image.asset('assets/studio/hudhud-${pose.name}.webp',
        width: pose == HudhudPose.welcome ? 84 : 48,
        excludeFromSemantics: true);
    if (!message) return art;
    final text = switch (pose) {
      HudhudPose.welcome => LearnerText.welcome,
      HudhudPose.listen => LearnerText.listen,
      HudhudPose.hint => LearnerText.hint,
      HudhudPose.cheer => 'أحسنت، واصل التعلّم!',
      HudhudPose.done => 'أحسنت! لنراجع الكلمات التي تعلّمتها.',
    };
    return Row(
        children: [art, const SizedBox(width: 8), Expanded(child: Text(text))]);
  }
}
