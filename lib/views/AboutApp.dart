import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:romanaappflutter/main.dart';

class AboutApp extends StatefulWidget {
  const AboutApp({Key? key}) : super(key: key);

  @override
  State<AboutApp> createState() => _AboutAppState();
}

class _AboutAppState extends State<AboutApp> {
  static const _aboutText =
      'تطبيق رمانة يقدم لك تجربة تسوق وتوصيل فريدة، حيث يمكنك اكتشاف مطاعم ومتاجر جديدة والاستمتاع بوجبات لذيذة والحصول على مستلزماتك اليومية بسهولة، كل ذلك من خلال خطوات بسيطة على هاتفك. مع رمانة، يمكنك الاستفادة من العروض والخصومات الحصرية على مختلف المطاعم والمتاجر، والاستمتاع بخيارات متنوعة وخدمة توصيل موثوقة وسريعة. كما يتيح لك التطبيق تقييم المطاعم وخدمات التوصيل ومشاركة تجربتك، مما يساعد على تحسين جودة الخدمة وتقديم تجربة أفضل للمستخدمين في جميع أنحاء العراق. اكتشف تجربة التسوق والتوصيل بطريقة أسهل وأكثر راحة مع رمانة.';

  static const _features = <({IconData icon, String title, String subtitle})>[
    (
      icon: Icons.restaurant_menu_rounded,
      title: 'مطاعم متنوعة',
      subtitle: 'اكتشف أفضل المطاعم والمتاجر قربك',
    ),
    (
      icon: Icons.local_shipping_rounded,
      title: 'توصيل سريع',
      subtitle: 'خدمة موثوقة حتى باب منزلك',
    ),
    (
      icon: Icons.local_offer_rounded,
      title: 'عروض حصرية',
      subtitle: 'خصومات وكوبونات على طلباتك',
    ),
    (
      icon: Icons.star_rounded,
      title: 'تقييم ومشاركة',
      subtitle: 'ساهم في تحسين تجربة الجميع',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final primary = myTheme.primaryColor;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => navigator?.pop(),
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Icon(Icons.arrow_back_ios_new, size: 16, color: primary),
          ),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          children: [
            _buildHero(primary),
            Transform.translate(
              offset: const Offset(0, -28),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  children: [
                    _buildStoryCard(primary),
                    const SizedBox(height: 18),
                    _buildFeaturesHeader(primary),
                    const SizedBox(height: 12),
                    ...List.generate(_features.length, (i) {
                      final f = _features[i];
                      return _buildFeatureTile(
                        primary: primary,
                        icon: f.icon,
                        title: f.title,
                        subtitle: f.subtitle,
                        index: i,
                      );
                    }),
                    const SizedBox(height: 18),
                    _buildFooterBadge(primary),
                    const SizedBox(height: 36),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(Color primary) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 56,
        bottom: 56,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            primary,
            primary.withValues(alpha: 0.85),
            const Color(0xFFFF6B6B),
          ],
        ),
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(36),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            padding: const EdgeInsets.all(14),
            child: Image.asset(
              'assets/images/icon.png',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Icon(
                Icons.local_dining_rounded,
                size: 48,
                color: primary,
              ),
            ),
          )
              .animate()
              .fadeIn(duration: 500.ms)
              .scale(
                begin: const Offset(0.7, 0.7),
                end: const Offset(1, 1),
                curve: Curves.easeOutBack,
                duration: 650.ms,
              ),
          const SizedBox(height: 18),
          Text(
            'رمانــة',
            style: GoogleFonts.cairo(
              fontSize: 34,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              height: 1.1,
            ),
          )
              .animate()
              .fadeIn(delay: 120.ms, duration: 450.ms)
              .slideY(begin: 0.3, end: 0, curve: Curves.easeOut),
          const SizedBox(height: 6),
          Text(
            'تجربة توصيل أسهل وأكثر راحة',
            style: GoogleFonts.cairo(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.92),
            ),
          )
              .animate()
              .fadeIn(delay: 220.ms, duration: 450.ms)
              .slideY(begin: 0.25, end: 0),
        ],
      ),
    );
  }

  Widget _buildStoryCard(Color primary) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.1),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'قصتنا',
                style: GoogleFonts.cairo(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: primary,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.auto_stories_rounded, color: primary, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 3,
            width: 48,
            decoration: BoxDecoration(
              color: primary,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _aboutText,
            textAlign: TextAlign.right,
            style: GoogleFonts.cairo(
              fontSize: 15,
              height: 1.75,
              color: Colors.grey.shade800,
            ),
          ),
        ],
      ),
    )
        .animate()
        .fadeIn(delay: 280.ms, duration: 500.ms)
        .slideY(begin: 0.12, end: 0, curve: Curves.easeOutCubic);
  }

  Widget _buildFeaturesHeader(Color primary) {
    return Align(
      alignment: Alignment.centerRight,
      child: Text(
        'لماذا رمانة؟',
        style: GoogleFonts.cairo(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: primary,
        ),
      ),
    )
        .animate()
        .fadeIn(delay: 380.ms, duration: 400.ms)
        .slideX(begin: 0.08, end: 0);
  }

  Widget _buildFeatureTile({
    required Color primary,
    required IconData icon,
    required String title,
    required String subtitle,
    required int index,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  title,
                  style: GoogleFonts.cairo(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  textAlign: TextAlign.right,
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  primary,
                  primary.withValues(alpha: 0.75),
                ],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
        ],
      ),
    )
        .animate()
        .fadeIn(delay: (420 + index * 90).ms, duration: 420.ms)
        .slideX(begin: 0.12, end: 0, curve: Curves.easeOutCubic)
        .scale(
          begin: const Offset(0.96, 0.96),
          end: const Offset(1, 1),
          delay: (420 + index * 90).ms,
          duration: 420.ms,
        );
  }

  Widget _buildFooterBadge(Color primary) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            primary.withValues(alpha: 0.08),
            const Color(0xFFFF6B6B).withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: primary.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'صُنع بحب في العراق',
            style: GoogleFonts.cairo(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: primary,
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.favorite_rounded, color: primary, size: 18)
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scale(
                begin: const Offset(1, 1),
                end: const Offset(1.2, 1.2),
                duration: 900.ms,
              ),
        ],
      ),
    )
        .animate()
        .fadeIn(delay: 780.ms, duration: 500.ms)
        .slideY(begin: 0.15, end: 0);
  }
}
