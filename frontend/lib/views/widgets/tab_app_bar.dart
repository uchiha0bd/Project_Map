import 'package:flutter/material.dart';
import '../profile_view.dart';

/// App bar shared by the History and Summary tabs (matches the dashboards).
class TabAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String subtitle;

  const TabAppBar({super.key, required this.subtitle});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('UTM Counter',
              style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w700, fontSize: 18)),
          Text(subtitle, style: const TextStyle(color: Colors.grey, fontSize: 11)),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'My profile',
          icon: const Icon(Icons.account_circle_outlined, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProfileView()),
          ),
        ),
      ],
    );
  }
}
