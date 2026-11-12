import "package:flutter/material.dart";

void main() {
  runApp(MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp();

  @override
  State<MyApp> createState() => _AppState();
}

class _AppState extends State<MyApp> {

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(child: Column(), width: MediaQuery.sizeOf(context).width * 0.20),
        Flexible(child: TextField(maxLines: null, keyboardType: TextInputType.multiline, expands: true, 
          decoration: InputDecoration(
            border: OutlineInputBorder(borderSide: BorderSide(color: Colors.black), borderRadius: BorderRadius.zero)
          )),),
      ],),), 
    );
  }
}
