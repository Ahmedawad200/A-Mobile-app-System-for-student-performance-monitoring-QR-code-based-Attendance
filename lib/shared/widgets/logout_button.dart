import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../auth/state/app_auth_state.dart';

class LogoutButton extends StatelessWidget {
  final bool showAsIcon;

  const LogoutButton({
    super.key,
    this.showAsIcon = true,
  });

  static const Color mainColor = Color(0xFFF37721); // 🟠 Orange

  /// Shared logout confirmation dialog used across Student, Teacher, and T.A.
  static Future<void> showLogoutDialog(BuildContext context) async {
    const mainColor = Color(0xFFF37721);

    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          contentPadding: const EdgeInsets.all(24),
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: mainColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.logout_rounded,
                  color: mainColor,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Logout',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: const Text(
            'Are you sure you want to logout from your account?',
            style: TextStyle(fontSize: 15),
            textAlign: TextAlign.center,
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: Colors.grey,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(dialogContext);
                      final navigator = Navigator.of(context);
                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (BuildContext loadingContext) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        },
                      );
                      try {
                        await AuthService.clearLoginSession().timeout(
                          const Duration(seconds: 10),
                          onTimeout: () => Future.value(),
                        );
                      } catch (e) {
                        debugPrint('Logout clearLoginSession error: $e');
                      } finally {
                        if (context.mounted) {
                          navigator.pop(); // Dismiss loading dialog
                          if (context.mounted) {
                            Provider.of<AppAuthState>(context, listen: false).setLoggedOut();
                            Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
                          }
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: mainColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Logout',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (showAsIcon) {
      return Tooltip(
        message: 'Logout',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => LogoutButton.showLogoutDialog(context),
          child: const Padding(
            padding: EdgeInsets.all(8),
            child: Icon(
              Icons.logout_rounded,
              color: mainColor,
              size: 22,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () => LogoutButton.showLogoutDialog(context),
        icon: const Icon(Icons.logout_rounded),
        label: const Text(
          'Logout',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: mainColor,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          elevation: 6,
          shadowColor: mainColor.withOpacity(0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}
