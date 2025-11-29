// lib/home.dart
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'dart:math' as math;

import 'camera.dart';
import 'bndbox.dart';
import 'models.dart';

class HomePage extends StatefulWidget {
  final List<CameraDescription> cameras;
  const HomePage(this.cameras, {super.key});

  @override
  HomePageState createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  String _model = "";
  List<dynamic> _recognitions = [];
  int _imageHeight = 0;
  int _imageWidth = 0;

  void onSelect(String model) {
    setState(() {
      _model = model;
      _recognitions = [];
    });
  }

  void setRecognitions(List<dynamic> recognitions, int imageHeight, int imageWidth) {
    setState(() {
      _recognitions = recognitions;
      _imageHeight = imageHeight;
      _imageWidth = imageWidth;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.of(context).size;
    return Scaffold(
      appBar: AppBar(title: const Text('Realtime Detection — Vinay')),
      body: _model == ""
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  ElevatedButton(child: const Text(ssd), onPressed: () => onSelect(ssd)),
                  const SizedBox(height: 8),
                  ElevatedButton(child: const Text(yolo), onPressed: () => onSelect(yolo)),
                  const SizedBox(height: 8),
                  ElevatedButton(child: const Text(mobilenet), onPressed: () => onSelect(mobilenet)),
                  const SizedBox(height: 8),
                  ElevatedButton(child: const Text(posenet), onPressed: () => onSelect(posenet)),
                ],
              ),
            )
          : Stack(
              children: [
                CameraWidget(widget.cameras, _model, setRecognitions),
                BndBox(
                  _recognitions,
                  math.max(_imageHeight, _imageWidth),
                  math.min(_imageHeight, _imageWidth),
                  screen.height,
                  screen.width,
                  _model,
                ),
                Positioned(
                  top: 16,
                  right: 16,
                  child: ElevatedButton(
                    child: const Text('Back'),
                    onPressed: () {
                      setState(() {
                        _model = "";
                      });
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
