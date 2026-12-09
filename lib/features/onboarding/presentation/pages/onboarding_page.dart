import 'package:flutter/material.dart';

import '../../../../core/widgets/app_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lottie/lottie.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../cubit/onboarding_cubit.dart';
import '../cubit/onboarding_state.dart';
import '../utils/onboarding_preloader.dart';

/// Onboarding screen featuring a persistent header (Skip / Back), a paginated
/// area ([PageView]) with large responsive Lottie illustrations and slide copy,
/// and a persistent footer containing page indicator dots and a primary CTA button.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    this.isReviewMode = false,
  });

  final bool isReviewMode;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with TickerProviderStateMixin {
  late final PageController _pageController;

  /// One controller per slide, created once for the lifetime of the screen so
  /// each illustration keeps its own progress and never restarts on a swipe.
  late final List<AnimationController> _lottieControllers;

  @override
  void initState() {
    super.initState();
    final initialIndex = context.read<OnboardingCubit>().state.currentIndex;
    _pageController = PageController(initialPage: initialIndex);

    _lottieControllers = List<AnimationController>.generate(
      AppAssets.onboardingAnimations.length,
      (index) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 4000),
      ),
    );

    // Preload onboarding assets if not already cached during Splash
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingPreloader.preloadOnboardingAssets(context);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Honour the OS "Reduce Motion" setting: pause the loops instead of
    // restarting them on every rebuild.
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    for (final controller in _lottieControllers) {
      if (disableAnimations) {
        if (controller.isAnimating) controller.stop();
      } else if (!controller.isAnimating) {
        controller.repeat();
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (final controller in _lottieControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onPageChanged(int index) {
    context.read<OnboardingCubit>().goToSlide(index);
  }

  /// Keeps the pager in sync when the index changes from the button, without
  /// touching the controller instance or the mounted pages.
  void _syncPageController(int targetIndex) {
    if (_pageController.hasClients &&
        _pageController.page?.round() != targetIndex) {
      _pageController.animateToPage(
        targetIndex,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  /// Slide copy in page order; the illustration is chosen by the same index.
  List<_SlideCopy> _slideCopy(AppLocalizations l10n) {
    final onboarding = l10n.onboarding;
    return [
      _SlideCopy(
        title: onboarding.slide1Title,
        subtitle: onboarding.slide1Subtitle,
      ),
      _SlideCopy(
        title: onboarding.slide2Title,
        subtitle: onboarding.slide2Subtitle,
      ),
      _SlideCopy(
        title: onboarding.slide3Title,
        subtitle: onboarding.slide3Subtitle,
      ),
    ];
  }

  String _animationFor(int index) {
    const assets = AppAssets.onboardingAnimations;
    return assets[index < assets.length ? index : assets.length - 1];
  }

  AnimationController _controllerFor(int index) {
    final controllers = _lottieControllers;
    final safeIndex =
        index < controllers.length ? index : controllers.length - 1;
    return controllers[safeIndex];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ??
        (theme.brightness == Brightness.dark
            ? AppSemanticColors.dark
            : AppSemanticColors.light);

    final isDark = theme.brightness == Brightness.dark;
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    // Static wordmark only acts as a safety fallback if an asset fails to load.
    final fallbackImageAsset =
        isDark ? AppAssets.logoDark : AppAssets.logoLight;
    final l10n = AppLocalizations.of(context);
    final slides = _slideCopy(l10n);
    final isCompact = MediaQuery.sizeOf(context).height < 700.0;

    return BlocConsumer<OnboardingCubit, OnboardingState>(
      listenWhen: (previous, current) =>
          previous.currentIndex != current.currentIndex ||
          previous.isCompleted != current.isCompleted,
      listener: (context, state) {
        if (state.isCompleted) {
          if (widget.isReviewMode || state.isReviewMode) {
            Navigator.of(context).pop();
          }
          return;
        }
        _syncPageController(state.currentIndex);
      },
      builder: (context, state) {
        return Scaffold(
          backgroundColor: colors.background,
          body: SafeArea(
            child: Column(
              children: [
                // 1. Persistent Header Bar (Back button in review mode + Skip text button)
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: isCompact ? 2.0 : 8.0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (widget.isReviewMode || state.isReviewMode)
                        IconButton(
                          key: const Key('onboarding_back_button'),
                          icon: Icon(Icons.arrow_back, color: colors.primary),
                          onPressed: () => Navigator.of(context).pop(),
                          tooltip: l10n.onboarding.back,
                        )
                      else
                        const SizedBox.shrink(),
                      TextButton(
                        key: const Key('onboarding_skip_button'),
                        onPressed: () =>
                            context.read<OnboardingCubit>().skipOnboarding(),
                        child: Text(
                          l10n.onboarding.skip,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Paginated Slide Area (Large Lottie Illustration + Title + Subtitle)
                Expanded(
                  child: PageView.builder(
                    key: const Key('onboarding_page_view'),
                    controller: _pageController,
                    onPageChanged: _onPageChanged,
                    itemCount: slides.length,
                    itemBuilder: (context, index) {
                      final copy = slides[index];
                      return _buildSlide(
                        key: Key('onboarding_slide_$index'),
                        animationKey: Key('onboarding_lottie_animation_$index'),
                        title: copy.title,
                        subtitle: copy.subtitle,
                        lottieAsset: _animationFor(index),
                        lottieController: _controllerFor(index),
                        fallbackAsset: fallbackImageAsset,
                        disableAnimations: disableAnimations,
                        theme: theme,
                        colors: colors,
                        isCompact: isCompact,
                      );
                    },
                  ),
                ),

                // 3. Persistent Footer Area (Page Indicator Dots + Next/Get Started Button)
                _buildFooter(
                  state: state,
                  l10n: l10n,
                  colors: colors,
                  isCompact: isCompact,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFooter({
    required OnboardingState state,
    required AppLocalizations l10n,
    required AppSemanticColors colors,
    required bool isCompact,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24.0,
        isCompact ? 10.0 : 14.0,
        24.0,
        isCompact ? 8.0 : 16.0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Page indicator dots — animate width/colour, never re-created.
          Row(
            key: const Key('onboarding_indicator'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              state.slideCount,
              (index) => _buildIndicatorDot(
                isActive: index == state.currentIndex,
                colors: colors,
              ),
            ),
          ),
          SizedBox(height: isCompact ? 10.0 : 14.0),
          AppButton(
            key: const Key('onboarding_next_button'),
            width: double.infinity,
            text: state.isLastSlide ? l10n.onboarding.getStarted : l10n.onboarding.next,
            backgroundColor: colors.primary,
            foregroundColor: colors.onPrimary,
            borderRadius: BorderRadius.circular(14),
            onPressed: () => context.read<OnboardingCubit>().nextSlide(),
          ),
        ],
      ),
    );
  }

  Widget _buildSlide({
    required Key key,
    required Key animationKey,
    required String title,
    required String subtitle,
    required String lottieAsset,
    required AnimationController lottieController,
    required String fallbackAsset,
    required bool disableAnimations,
    required ThemeData theme,
    required AppSemanticColors colors,
    required bool isCompact,
  }) {
    final gutter = isCompact ? 16.0 : 20.0;

    return LayoutBuilder(
      key: key,
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final scroll = constraints.maxHeight < 380 || textScale > 1.3;
        final artwork = SizedBox(
          key: animationKey,
          width: double.infinity,
          height: scroll
              ? (constraints.maxHeight * .48).clamp(100.0, 260.0).toDouble()
              : double.infinity,
          child: _buildIllustration(
            lottieAsset: lottieAsset,
            lottieController: lottieController,
            fallbackAsset: fallbackAsset,
            disableAnimations: disableAnimations,
          ),
        );
        final content = Column(
          children: [
            if (scroll) artwork else Expanded(child: artwork),
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 4),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colors.headingText, fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: colors.mutedText),
              ),
            ),
          ],
        );
        return scroll
            ? RefreshIndicator(
                onRefresh: () async {},
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: content,
                ),
              )
            : content;
      },
    );
  }

  Widget _buildIllustration({
    required String lottieAsset,
    required AnimationController lottieController,
    required String fallbackAsset,
    required bool disableAnimations,
  }) {
    if (disableAnimations) {
      return Image.asset(
        fallbackAsset,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        width: double.infinity,
        height: double.infinity,
      );
    }

    return Lottie.asset(
      lottieAsset,
      controller: lottieController,
      fit: BoxFit.contain,
      alignment: Alignment.center,
      width: double.infinity,
      height: double.infinity,
      // Multi-MB JSON: parse away from the UI isolate.
      backgroundLoading: true,
      onLoaded: (composition) {
        if (!mounted) return;
        lottieController.duration = composition.duration;
        if (!disableAnimations && !lottieController.isAnimating) {
          lottieController.repeat();
        }
      },
      errorBuilder: (context, error, stackTrace) {
        // Never break onboarding if an asset fails to load.
        return Image.asset(
          fallbackAsset,
          fit: BoxFit.contain,
          alignment: Alignment.center,
          width: double.infinity,
          height: double.infinity,
        );
      },
    );
  }

  Widget _buildIndicatorDot({
    required bool isActive,
    required AppSemanticColors colors,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.symmetric(horizontal: 4.0),
      height: 8.0,
      width: isActive ? 24.0 : 8.0,
      decoration: BoxDecoration(
        color: isActive ? colors.primary : colors.inactiveNavigation,
        borderRadius: BorderRadius.circular(4.0),
      ),
    );
  }
}

/// Title/subtitle pair for a single onboarding slide.
class _SlideCopy {
  const _SlideCopy({required this.title, required this.subtitle});

  final String title;
  final String subtitle;
}
