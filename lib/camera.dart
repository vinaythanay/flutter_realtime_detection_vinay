import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as imglib;
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:tflite_flutter_processing/tflite_flutter_processing.dart';
import 'models.dart';

typedef RecognitionCallback = void Function(List<dynamic> recognitions, int imageHeight, int imageWidth);

class CameraWidget extends StatefulWidget {
  final List<CameraDescription> cameras;
  final String model;
  final RecognitionCallback setRecognitions;

  const CameraWidget(this.cameras, this.model, this.setRecognitions, {super.key});

  @override
  CameraWidgetState createState() => CameraWidgetState();
}

class CameraWidgetState extends State<CameraWidget> {
  CameraController? controller;
  bool isDetecting = false;

  Interpreter? _interpreter;
  ImageProcessor? _imageProcessor;
  TensorImage? _inputImage;
  TensorBuffer? _outputBuffer;
  int inputSize = 224; // default, overridden per model
  // FIX: Use TensorType instead of TfLiteType
  TensorType inputType = TensorType.uint8;
  TensorType outputType = TensorType.float32;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initInterpreterForModel(String model) async {
    // Clean old interpreter
    _interpreter?.close();
    _interpreter = null;
    _imageProcessor = null;
    _inputImage = null;
    _outputBuffer = null;

    try {
      switch (model) {
        case mobilenet:
          _interpreter = await Interpreter.fromAsset('mobilenet_v1_1.0_224.tflite');
          inputSize = 224;
          // FIX: Use TensorType
          inputType = TensorType.uint8; 
          _imageProcessor = ImageProcessorBuilder()
              .add(ResizeOp(inputSize, inputSize, ResizeMethod.BILINEAR))
              .build();
          break;

        case ssd:
          _interpreter = await Interpreter.fromAsset('ssd_mobilenet.tflite');
          inputSize = 300;
          inputType = TensorType.uint8;
          _imageProcessor = ImageProcessorBuilder()
              .add(ResizeOp(inputSize, inputSize, ResizeMethod.BILINEAR))
              .build();
          break;

        case yolo:
          _interpreter = await Interpreter.fromAsset('yolov2_tiny.tflite');
          inputSize = 416; // common size; adjust if your model differs
          inputType = TensorType.float32;
          _imageProcessor = ImageProcessorBuilder()
              .add(ResizeOp(inputSize, inputSize, ResizeMethod.BILINEAR))
              .add(NormalizeOp(0, 255)) // normalize to 0..1 if model expects floats
              .build();
          break;

        case posenet:
          _interpreter = await Interpreter.fromAsset('posenet_mv1_075_float_from_checkpoints.tflite');
          inputSize = 257;
          inputType = TensorType.float32;
          _imageProcessor = ImageProcessorBuilder()
              .add(ResizeOp(inputSize, inputSize, ResizeMethod.BILINEAR))
              .add(NormalizeOp(0, 255))
              .build();
          break;

        default:
          // default to ssd
          _interpreter = await Interpreter.fromAsset('ssd_mobilenet.tflite');
          inputSize = 300;
          inputType = TensorType.uint8;
          _imageProcessor = ImageProcessorBuilder()
              .add(ResizeOp(inputSize, inputSize, ResizeMethod.BILINEAR))
              .build();
      }
    } catch (e) {
      debugPrint('Interpreter load error: $e');
    }
  }

  Future<void> _initCamera() async {
    if (widget.cameras.isEmpty) return;
    controller = CameraController(widget.cameras[0], ResolutionPreset.medium, enableAudio: false);

    try {
      await controller!.initialize();
      if (!mounted) return;
      setState(() {});
      // Prepare interpreter for initial model
      await _initInterpreterForModel(widget.model);
      controller!.startImageStream((CameraImage img) async {
        if (!isDetecting) {
          isDetecting = true;
          try {
            // If model changed, re-init interpreter
            if (_interpreter == null) {
              await _initInterpreterForModel(widget.model);
            }
            // Convert camera image to image package format
            final imglib.Image converted = _convertYUV420ToImage(img);
            // Build TensorImage
            _inputImage = TensorImage.fromImage(converted);
            // Preprocess (resize, normalize)
            if (_imageProcessor != null) {
              _inputImage = _imageProcessor!.process(_inputImage!);
            }
            // Run inference according to model
            final recognitions = await _runInference(widget.model, _inputImage!);
            widget.setRecognitions(recognitions, img.height, img.width);
          } catch (e) {
            debugPrint('Inference error: $e');
          }
          isDetecting = false;
        }
      });
    } on CameraException catch (e) {
      debugPrint('Camera error: ${e.code} ${e.description}');
    } catch (e) {
      debugPrint('Camera init error: $e');
    }
  }

  // Convert YUV420 -> image package Image (RGB)
  imglib.Image _convertYUV420ToImage(CameraImage image) {
    final int width = image.width;
    final int height = image.height;
    
    // --- FIXED: Use named parameters 'width' and 'height' ---
    final imglib.Image img = imglib.Image(width: width, height: height);

    final Planes = image.planes;
    final Uint8List y = Planes[0].bytes;
    final Uint8List u = Planes[1].bytes;
    final Uint8List v = Planes[2].bytes;

    final int strideY = Planes[0].bytesPerRow;
    final int strideU = Planes[1].bytesPerRow;
    final int strideV = Planes[2].bytesPerRow;
    final int pixelStrideU = Planes[1].bytesPerPixel ?? 1;
    final int pixelStrideV = Planes[2].bytesPerPixel ?? 1;

    int uvIndex = 0;
    for (int h = 0; h < height; h++) {
      for (int w = 0; w < width; w++) {
        final int yIndex = h * strideY + w;
        final int uvRow = (h / 2).floor();
        final int uvCol = (w / 2).floor();
        final int uIndex = uvRow * strideU + uvCol * pixelStrideU;
        final int vIndex = uvRow * strideV + uvCol * pixelStrideV;

        final int Y = y[yIndex];
        final int U = u[uIndex];
        final int V = v[vIndex];

        int r = (Y + (1.370705 * (V - 128))).round();
        int g = (Y - (0.337633 * (U - 128)) - (0.698001 * (V - 128))).round();
        int b = (Y + (1.732446 * (U - 128))).round();

        r = r.clamp(0, 255);
        g = g.clamp(0, 255);
        b = b.clamp(0, 255);

        img.setPixelRgba(w, h, r, g, b, 255);
        uvIndex++;
      }
    }
    return img;
  }

  Future<List<dynamic>> _runInference(String model, TensorImage inputImage) async {
    if (_interpreter == null) return [];
    final List<dynamic> results = [];

    if (model == mobilenet) {
      // MobileNet classification – single output vector
      // FIX: Use TensorType.float32
      final outputBuffer = TensorBuffer.createFixedSize(<int>[1, 1001], TensorType.float32);
      
      // Use inputImage.buffer directly
      _interpreter!.run(inputImage.buffer, outputBuffer.buffer);
      
      // decode top scores
      final scores = outputBuffer.getDoubleList();
      final top = _getTopN(scores, 5);
      for (final t in top) {
        results.add({
          "label": t['label'],
          "confidence": t['score'],
        });
      }
      return results;
    } else if (model == posenet) {
      // PoseNet returns keypoints – varies by model. We'll run and return raw outputs.
      // FIX: Use TensorType.float32
      final output1 = TensorBuffer.createFixedSize([1, 9, 9, 17], TensorType.float32);
      _interpreter!.run(inputImage.buffer, output1.buffer);
      results.add({
        "label": "posenet",
        "keypoints": output1.getDoubleList(), // consumer will need specialized decode (but we pass raw)
      });
      return results;
    } else if (model == yolo) {
      // YOLO tiny: run and decode - this is a simple decoder that supports common tiny output size
      // Many yolov2 tflite return [1,2535,6] or [1,1,2535,6] depending on export. We'll try common format.
      final outputShapes = _interpreter!.getOutputTensors().map((t) => t.shape).toList();
      // Create buffers based on first output
      final outTensor = _interpreter!.getOutputTensors()[0];
      final outType = outTensor.type;
      TensorBuffer outputBuffer = TensorBuffer.createFixedSize(outTensor.shape, outType);
      _interpreter!.run(inputImage.buffer, outputBuffer.buffer);
      
      final floats = outputBuffer.getDoubleList();
      
      // Try to chunk into rows of 6
      final List<Map<String, dynamic>> parsed = [];
      for (int i = 0; i + 5 < floats.length; i += 6) {
        final score = floats[i + 4];
        if (score > 0.2) {
          final cx = floats[i];
          final cy = floats[i + 1];
          final w = floats[i + 2];
          final h = floats[i + 3];
          final cls = floats[i + 5].toInt();
          parsed.add({
            "rect": {"x": (cx - w / 2), "y": (cy - h / 2), "w": w, "h": h},
            "confidenceInClass": score,
            "detectedClass": cls.toString()
          });
        }
      }
      return parsed;
    } else {
      // SSD MobileNet: tflite usually returns a map with locations, classes, scores, num
      // We'll allocate expected buffers
      // FIX: Use TensorType.float32
      final outputLocations = TensorBuffer.createFixedSize([1, 10, 4], TensorType.float32);
      final outputClasses = TensorBuffer.createFixedSize([1, 10], TensorType.float32);
      final outputScores = TensorBuffer.createFixedSize([1, 10], TensorType.float32);
      final numDetections = TensorBuffer.createFixedSize([1], TensorType.float32);

      final outputs = {
        0: outputLocations.buffer,
        1: outputClasses.buffer,
        2: outputScores.buffer,
        3: numDetections.buffer,
      };

      // Run with named outputs if supported
      try {
        _interpreter!.runForMultipleInputs([inputImage.buffer], outputs);
      } catch (e) {
        // Fallback simple run
        final out = List.filled(outputLocations.buffer.lengthInBytes ~/ 4, 0.0);
        _interpreter!.run(inputImage.buffer, outputLocations.buffer);
      }

      final locs = outputLocations.getDoubleList();
      final classes = outputClasses.getDoubleList();
      final scores = outputScores.getDoubleList();
      final n = numDetections.getDoubleList()[0].toInt();

      final parsed = <Map<String, dynamic>>[];
      for (int i = 0; i < n; i++) {
        final yMin = locs[i * 4 + 0];
        final xMin = locs[i * 4 + 1];
        final yMax = locs[i * 4 + 2];
        final xMax = locs[i * 4 + 3];
        final cls = classes[i].toInt();
        final score = scores[i];
        if (score > 0.3) {
          parsed.add({
            "rect": {"x": xMin, "y": yMin, "w": (xMax - xMin), "h": (yMax - yMin)},
            "confidenceInClass": score,
            "detectedClass": cls.toString()
          });
        }
      }
      return parsed;
    }
  }

  // Helper: get top N classifications
  List<Map<String, dynamic>> _getTopN(List<double> scores, int n) {
    final List<Map<String, dynamic>> list = [];
    for (int i = 0; i < scores.length; i++) {
      list.add({"index": i, "score": scores[i]});
    }
    list.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));
    final top = list.take(n).map((e) {
      final label = 'class_${e['index']}';
      return {"label": label, "score": e['score'] as double};
    }).toList();
    return top;
  }

  @override
  void dispose() {
    controller?.dispose();
    _interpreter?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (controller == null || !controller!.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return CameraPreview(controller!);
  }
}