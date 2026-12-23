import 'package:flutter/material.dart';

void main() {
  runApp(const MyFounderHqDesktop());
}

class MyFounderHqDesktop extends StatelessWidget {
  const MyFounderHqDesktop({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF7963CE);
    return MaterialApp(
      title: 'MyFounderHQ',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          surface: const Color(0xFF15151A),
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF15151A),
      ),
      home: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                decoration: const BoxDecoration(
                  color: Color(0xFF1D1D24),
                  border: Border(bottom: BorderSide(color: Color(0xFF32323B))),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.dashboard_outlined, color: Color(0xFFB8A6FF), size: 26),
                    SizedBox(width: 12),
                    Text('MyFounderHQ™', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.desktop_windows_outlined, size: 44, color: Color(0xFFB8A6FF)),
                      SizedBox(height: 18),
                      Text('MyFounderHQ', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
                      SizedBox(height: 8),
                      Text('Desktop shell', style: TextStyle(color: Color(0xFFB1B1BC), fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
