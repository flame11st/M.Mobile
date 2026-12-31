import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mmobile/Services/product_analytics.dart';
import 'package:mmobile/Widgets/Providers/loader_state.dart';
import 'package:provider/provider.dart';
import 'loading_animation.dart';
import 'my_movies.dart';
import 'Providers/user_state.dart';
import 'Shared/md3_ui.dart';
import 'Shared/m_snack_bar.dart';

class MHome extends StatefulWidget {
  @override
  MHomeState createState() {
    return MHomeState();
  }
}

class MHomeState extends State<MHome> with RestorationMixin {
  StreamSubscription<dynamic>? _subscription;
  final _selectedRootTab = RestorableInt(0);
  final NavigatorObserver _actionFeedbackNavigationObserver =
      MSnackBar.createNavigationObserver();
  static const _anonymousBootstrapTimeout = Duration(seconds: 8);
  bool _anonymousBootstrapInFlight = false;
  bool _productExperienceRecorded = false;
  String? _anonymousBootstrapError;

  @override
  String? get restorationId => 'movieDiaryHome';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_selectedRootTab, 'selectedRootTab');
  }

  Future<void> _handlePurchaseUpdates(List<PurchaseDetails> purchases) async {
    final userState = Provider.of<UserState>(context, listen: false);

    if (purchases.isEmpty) return;

    for (final purchase in purchases.where(
      (candidate) => candidate.productID == 'premium_purchase',
    )) {
      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        final verified = await userState.activateLifetimePremiumFromStore(
          platform: purchase.verificationData.source,
          productId: purchase.productID,
          verificationData: purchase.verificationData.serverVerificationData,
          purchaseId: purchase.purchaseID,
        );
        if (!verified) {
          MSnackBar.showSnackBar(
            'Your purchase could not be verified yet. Please try Restore Purchase.',
            false,
          );
          continue;
        }
        if (purchase.pendingCompletePurchase) {
          await InAppPurchase.instance.completePurchase(purchase);
        }
        final restored = purchase.status == PurchaseStatus.restored;
        MSnackBar.showSnackBar(
          restored
              ? 'Premium features successfully restored'
              : 'Premium features successfully unlocked',
          true,
        );
        unawaited(
          _trackPremiumCompletion(
            purchase,
            restored ? 'restored' : 'purchased',
          ),
        );
      } else if (purchase.status == PurchaseStatus.error) {
        MSnackBar.showSnackBar(
          'Your app store did not complete the purchase. Please try again.',
          false,
        );
      } else if (purchase.status == PurchaseStatus.pending) {
        MSnackBar.showSnackBar(
          'Your request is being processed. It can take a while',
          true,
        );
      }
    }
  }

  Future<void> _trackPremiumCompletion(
    PurchaseDetails purchase,
    String outcome,
  ) async {
    final transitionId = _purchaseTransitionId(purchase);
    await ProductAnalytics.instance.track(
      ProductAnalyticsEventName.premiumCompleted,
      parameters: {
        ProductAnalyticsParameter.outcomeCategory: outcome,
        ProductAnalyticsParameter.premiumState: 'owned',
        ProductAnalyticsParameter.sourceSurface: 'premium',
      },
      transitionId: transitionId,
    );
    await ProductAnalytics.instance.track(
      outcome == 'restored'
          ? ProductAnalyticsEventName.premiumRestored
          : ProductAnalyticsEventName.premiumPurchaseCompleted,
      parameters: {
        ProductAnalyticsParameter.isPremium: true,
        ProductAnalyticsParameter.premiumState: 'owned',
        ProductAnalyticsParameter.sourceSurface: 'premium',
        ProductAnalyticsParameter.outcomeCategory: outcome,
      },
      transitionId: '$transitionId:$outcome',
    );
  }

  static String _purchaseTransitionId(PurchaseDetails purchase) =>
      purchase.purchaseID ??
      '${purchase.productID}:${purchase.transactionDate ?? purchase.status.name}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _subscription != null) {
        return;
      }

      final Stream purchaseUpdates = InAppPurchase.instance.purchaseStream;
      _subscription = purchaseUpdates.listen((purchases) {
        unawaited(_handlePurchaseUpdates(purchases));
      });
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _selectedRootTab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userState = Provider.of<UserState>(context);
    final loaderState = Provider.of<LoaderState>(context);

    Widget widgetToReturn = _buildStartupSurface(
      loadingLabel: 'Loading your MovieDiary',
      body: 'Setting up your taste profile, lists, and recommendations.',
    );
    if (userState.isAppLoaded) {
      if (userState.isUserAuthorizedOrInIncognitoMode) {
        _recordProductExperienceAfterFrame(userState);
        widgetToReturn = MyMovies(
          initialNavigationIndex: _selectedRootTab.value,
          onNavigationIndexChanged: (index) {
            _selectedRootTab.value = index;
          },
        );
      } else {
        if (_anonymousBootstrapError == null) {
          _bootstrapAnonymousOnboarding(userState);
        }
        widgetToReturn = _buildStartupSurface(
          loadingLabel: _anonymousBootstrapInFlight
              ? 'Starting guest mode'
              : 'Preparing your first session',
          body:
              _anonymousBootstrapError ??
              'We are creating a private MovieDiary session so you can start rating movies right away.',
          showRetry: _anonymousBootstrapError != null,
        );
      }
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Md3Colors.background,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: MaterialApp(
        title: 'MovieDiary',
        debugShowCheckedModeBanner: false,
        restorationScopeId: 'movieDiaryApp',
        navigatorObservers: [_actionFeedbackNavigationObserver],
        home: Stack(
          children: <Widget>[
            widgetToReturn,
            if (userState.apiConfigurationNotice != null)
              Positioned(
                top: 0,
                left: 16,
                right: 16,
                child: SafeArea(
                  minimum: const EdgeInsets.only(top: 12),
                  child: ApiConnectionNotice(
                    message: userState.apiConfigurationNotice!,
                    retrying: userState.apiConfigurationRetrying,
                    onRetry: () {
                      unawaited(userState.retryApiConfiguration());
                    },
                  ),
                ),
              ),
            if (loaderState.isLoaderVisible) const LoadingAnimation(),
          ],
        ),
        theme: MovieDiaryTheme.light().copyWith(
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: CupertinoPageTransitionsBuilder(),
              TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
            },
          ),
        ),
      ),
    );
  }

  void _recordProductExperienceAfterFrame(UserState userState) {
    if (_productExperienceRecorded) {
      return;
    }
    _productExperienceRecorded = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(userState.monetization.markMeaningfulProductExperience());
      }
    });
  }

  void _bootstrapAnonymousOnboarding(UserState userState) {
    if (_anonymousBootstrapInFlight) {
      return;
    }

    _anonymousBootstrapInFlight = true;
    _anonymousBootstrapError = null;
    Future.microtask(() async {
      try {
        final wasAlreadyStarted = userState.onboardingStarted;
        final created = await userState.ensureAnonymousProfile().timeout(
          _anonymousBootstrapTimeout,
        );
        if (!created) {
          throw Exception('Guest mode request was rejected.');
        }

        await userState.setOnboardingStage(OnboardingStage.rating);
        if (!wasAlreadyStarted) {
          await ProductAnalytics.instance.track(
            ProductAnalyticsEventName.onboardingStarted,
            parameters: const {
              ProductAnalyticsParameter.sourceSurface: 'onboarding',
            },
            transitionId: userState.userId,
          );
        }
      } catch (error) {
        debugPrint('Anonymous bootstrap failed: $error');
        if (!mounted) {
          return;
        }

        setState(() {
          _anonymousBootstrapInFlight = false;
          _anonymousBootstrapError =
              'MovieDiary could not start a guest session. Check your connection, then try again.';
        });
        return;
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _anonymousBootstrapInFlight = false;
        _anonymousBootstrapError = null;
      });
    });
  }

  Widget _buildStartupSurface({
    required String loadingLabel,
    required String body,
    bool showRetry = false,
  }) {
    return Scaffold(
      backgroundColor: Md3Colors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(),
              const Image(
                image: AssetImage('Assets/mdIcon_V_with_effect.png'),
                width: 72,
                height: 72,
              ),
              const SizedBox(height: 24),
              const Text(
                'MovieDiary',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 30,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: Md3Colors.text,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                loadingLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: Md3Colors.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: Md3Colors.muted,
                ),
              ),
              const SizedBox(height: 24),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: showRetry
                    ? Md3PrimaryButton(
                        key: const ValueKey('retryGuestMode'),
                        text: 'Try Again',
                        icon: Icons.refresh_rounded,
                        onPressed: () {
                          setState(() {
                            _anonymousBootstrapInFlight = false;
                            _anonymousBootstrapError = null;
                          });
                        },
                      )
                    : const SizedBox(
                        key: ValueKey('startupSpinner'),
                        height: 48,
                        child: Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.6,
                              color: Md3Colors.primary,
                            ),
                          ),
                        ),
                      ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

class ApiConnectionNotice extends StatelessWidget {
  const ApiConnectionNotice({
    super.key,
    required this.message,
    required this.onRetry,
    this.retrying = false,
  });

  final String message;
  final VoidCallback onRetry;
  final bool retrying;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Secure connection notice',
      child: Material(
        color: Colors.transparent,
        child: Md3Card(
          color: Md3Colors.surface,
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: Md3Colors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    Icons.shield_outlined,
                    color: Md3Colors.primary,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Connection protected',
                      style: TextStyle(
                        color: Md3Colors.text,
                        fontSize: 16,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: const TextStyle(
                        color: Md3Colors.muted,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: retrying ? null : onRetry,
                        icon: retrying
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 20),
                        label: Text(retrying ? 'Refreshing' : 'Try Again'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: Md3Colors.primary,
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
