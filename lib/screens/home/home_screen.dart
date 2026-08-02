import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/presence_service.dart';
import '../auth/login_screen.dart';
import 'feed_screen.dart';
import 'search_screen.dart';
import 'create_post_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  final _myId = AuthService().currentUserId;

  @override
  void initState() {
    super.initState();
    if (_myId != null) PresenceService.instance.start(_myId!);
  }

  List<Widget> get _pages => [
        const FeedScreen(),
        const SearchScreen(),
        CreatePostScreen(onCancel: () => setState(() => _index = 0)),
        const NotificationsScreen(),
        ProfileScreen(userId: _myId!),
      ];

  @override
  Widget build(BuildContext context) {
    // Safety net: if there's no active session (e.g. the user got here
    // without being logged in), bounce to the login screen instead of
    // crashing on a null user id.
    if (_myId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      });
      return Scaffold(
        backgroundColor: context.palette.card,
        body: const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple)),
      );
    }

    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), activeIcon: Icon(Icons.home), label: 'Feed'),
          BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Search'),
          BottomNavigationBarItem(
            icon: CircleAvatar(
              radius: 14,
              backgroundColor: AppColors.primaryPurple,
              child: Icon(Icons.add, color: Colors.white, size: 18),
            ),
            label: 'Post',
          ),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_outlined), activeIcon: Icon(Icons.notifications), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), activeIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
