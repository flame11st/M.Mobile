import 'package:mmobile/Helpers/ad_inventory.dart';
import 'package:mmobile/Objects/recommendation_discovery_session.dart';
import 'package:mmobile/Services/product_analytics.dart';
import 'package:mmobile/Services/service_agent.dart';

/// Persists SDK-authoritative reward value before any generation attempt.
///
/// UXR74 owns the optional sheet and provider playback. This service owns only
/// the durable handoff from UXR69's authoritative callback to UXR73's ledger;
/// it never starts recommendation generation.
class RewardedDeckCreditService {
  RewardedDeckCreditService({
    ServiceAgent? serviceAgent,
    ProductAnalytics? analytics,
  }) : _serviceAgent = serviceAgent ?? ServiceAgent(),
       _analytics = analytics ?? ProductAnalytics.instance;

  final ServiceAgent _serviceAgent;
  final ProductAnalytics _analytics;

  Future<RewardedDeckCreditGrant?> grantAuthoritativeReward({
    required String userId,
    required AuthoritativeAdReward reward,
  }) async {
    if (userId.isEmpty ||
        reward.idempotencyKey.isEmpty ||
        reward.amount <= 0 ||
        reward.type.trim().isEmpty) {
      return null;
    }

    // The SDK callback controls UX only. Durable value is created exclusively
    // by Google's signed SSV callback, so wait for that server-side grant.
    for (var attempt = 0; attempt < 8; attempt++) {
      final allowance = await _serviceAgent.getRecommendationAllowance(userId);
      await trackRewardedCreditTransitions(allowance, analytics: _analytics);
      if (allowance != null && allowance.rewardedCreditsAvailable > 0) {
        return RewardedDeckCreditGrant(
          granted: true,
          alreadyProcessed: false,
          limitReached: false,
          creditId: null,
          allowance: allowance,
        );
      }
      if (attempt < 7) {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
    return null;
  }

  Future<RecommendationAllowance?> refreshAllowance(String userId) async {
    final allowance = await _serviceAgent.getRecommendationAllowance(userId);
    await trackRewardedCreditTransitions(allowance, analytics: _analytics);
    return allowance;
  }
}
