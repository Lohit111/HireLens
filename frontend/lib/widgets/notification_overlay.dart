import 'package:flutter/material.dart';

/// Global notification overlay key for showing in-app notifications
final GlobalKey<OverlayState> notificationOverlayKey = GlobalKey<OverlayState>();

/// In-app notification widget for displaying foreground messages
class InAppNotificationOverlay extends StatefulWidget {
  final String title;
  final String body;
  final Duration duration;
  final VoidCallback? onTap;
  final Color backgroundColor;
  final Color textColor;

  const InAppNotificationOverlay({
    required this.title,
    required this.body,
    this.duration = const Duration(seconds: 4),
    this.onTap,
    this.backgroundColor = Colors.blue,
    this.textColor = Colors.white,
    super.key,
  });

  @override
  State<InAppNotificationOverlay> createState() =>
      _InAppNotificationOverlayState();
}

class _InAppNotificationOverlayState extends State<InAppNotificationOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animationController, curve: Curves.easeOut));

    _animationController.forward();

    // Auto-dismiss after duration
    Future.delayed(widget.duration, _dismiss);
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    await _animationController.reverse();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slideAnimation,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              decoration: BoxDecoration(
                color: widget.backgroundColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: InkWell(
                onTap: widget.onTap ?? _dismiss,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: TextStyle(
                                color: widget.textColor,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.body,
                              style: TextStyle(
                                color: widget.textColor,
                                fontSize: 14,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: Icon(Icons.close, color: widget.textColor),
                        onPressed: _dismiss,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Show in-app notification
void showInAppNotification(
  BuildContext context, {
  required String title,
  required String body,
  Duration duration = const Duration(seconds: 4),
  VoidCallback? onTap,
  Color backgroundColor = Colors.blue,
  Color textColor = Colors.white,
}) {
  Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      pageBuilder: (context, animation, secondaryAnimation) {
        return InAppNotificationOverlay(
          title: title,
          body: body,
          duration: duration,
          onTap: onTap,
          backgroundColor: backgroundColor,
          textColor: textColor,
        );
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return child;
      },
    ),
  );
}

/// Show job match notification with custom styling
void showJobMatchNotification(
  BuildContext context, {
  required String jobTitle,
  required double matchScore,
}) {
  final backgroundColor = matchScore >= 80
      ? Colors.green // Strong fit
      : matchScore >= 70
          ? Colors.orange // Good fit
          : Colors.red; // Poor fit

  showInAppNotification(
    context,
    title: '🎯 Job Match: $jobTitle',
    body: 'You matched ${matchScore.toStringAsFixed(0)}% with this position!',
    backgroundColor: backgroundColor,
    textColor: Colors.white,
  );
}
