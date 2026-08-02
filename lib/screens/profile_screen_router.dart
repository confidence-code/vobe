import 'package:flutter/material.dart';
import 'home/profile_screen.dart';

void openProfile(BuildContext context, String userId) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ProfileScreen(userId: userId)),
  );
}