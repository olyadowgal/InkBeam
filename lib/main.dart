import 'package:flutter/material.dart';

void main() => runApp(const InkBeamApp());

class InkBeamApp extends StatelessWidget {
  const InkBeamApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    title: 'InkBeam',
    home: Scaffold(
      body: Center(child: Text('InkBeam')),
    ),
  );
}
