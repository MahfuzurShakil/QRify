import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── Play Store review prompt ────────────────────────────────────────────────
// কয়েকবার সফল scan/generate এর পর Google Play এর in-app review dialog দেখাও।
// যে user আগেই review দিয়েছে, Google নিজেই তাকে আর dialog দেখায় না।
class ReviewService {
  static const _countKey = 'success_actions';
  static const _lastAskKey = 'review_last_ask';
  static const _milestones = {3, 10, 25, 60};
  static const _minGap = Duration(days: 20);

  static Future<void> onSuccessAction() async {
    try {
      final p = await SharedPreferences.getInstance();
      final count = (p.getInt(_countKey) ?? 0) + 1;
      await p.setInt(_countKey, count);
      if (!_milestones.contains(count)) return;

      final last = p.getInt(_lastAskKey);
      if (last != null &&
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(last)) <
              _minGap) {
        return;
      }

      final review = InAppReview.instance;
      if (!await review.isAvailable()) return;
      // Result screen আগে দেখুক, তারপর review dialog
      await Future.delayed(const Duration(milliseconds: 1500));
      await review.requestReview();
      await p.setInt(_lastAskKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }
}
