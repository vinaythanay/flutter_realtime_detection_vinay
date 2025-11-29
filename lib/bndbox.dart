// lib/bndbox.dart
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'models.dart';

class BndBox extends StatelessWidget {
  final List<dynamic> results;
  final int previewH;
  final int previewW;
  final double screenH;
  final double screenW;
  final String model;

  const BndBox(
    this.results,
    this.previewH,
    this.previewW,
    this.screenH,
    this.screenW,
    this.model, {
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    List<Widget> _renderBoxes() {
      return results.map((re) {
        final rect = re['rect'] as Map<String, dynamic>? ?? {};
        final double _x = (rect['x'] as num?)?.toDouble() ?? 0.0;
        final double _y = (rect['y'] as num?)?.toDouble() ?? 0.0;
        final double _w = (rect['w'] as num?)?.toDouble() ?? 0.0;
        final double _h = (rect['h'] as num?)?.toDouble() ?? 0.0;

        double scaleW, scaleH, x, y, w, h;

        if (screenH / screenW > previewH / previewW) {
          scaleW = screenH / previewH * previewW;
          scaleH = screenH;
          final difW = (scaleW - screenW) / scaleW;
          x = (_x - difW / 2) * scaleW;
          w = _w * scaleW;
          if (_x < difW / 2) w -= (difW / 2 - _x) * scaleW;
          y = _y * scaleH;
          h = _h * scaleH;
        } else {
          scaleH = screenW / previewW * previewH;
          scaleW = screenW;
          final difH = (scaleH - screenH) / scaleH;
          x = _x * scaleW;
          w = _w * scaleW;
          y = (_y - difH / 2) * scaleH;
          h = _h * scaleH;
          if (_y < difH / 2) h -= (difH / 2 - _y) * scaleH;
        }

        final label = re['detectedClass']?.toString() ?? re['label']?.toString() ?? 'obj';
        final confidence = (re['confidenceInClass'] ?? re['confidence']) is double
            ? ((re['confidenceInClass'] ?? re['confidence']) as double)
            : (re['confidenceInClass'] ?? re['confidence']) != null
                ? double.tryParse((re['confidenceInClass'] ?? re['confidence']).toString()) ?? 0.0
                : 0.0;

        return Positioned(
          left: math.max(0, x),
          top: math.max(0, y),
          width: w,
          height: h,
          child: Container(
            padding: const EdgeInsets.only(top: 5.0, left: 5.0),
            decoration: BoxDecoration(
              border: Border.all(
                color: const Color.fromRGBO(37, 213, 253, 1.0),
                width: 3.0,
              ),
            ),
            child: Text(
              "$label ${(confidence * 100).toStringAsFixed(0)}%",
              style: const TextStyle(
                color: Color.fromRGBO(37, 213, 253, 1.0),
                fontSize: 14.0,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      }).toList();
    }

    List<Widget> _renderKeypoints() {
      final lists = <Widget>[];
      for (final re in results) {
        final keypoints = re['keypoints'] as Map<String, dynamic>? ?? {};
        final list = keypoints.values.map<Widget>((k) {
          final _x = (k['x'] as num?)?.toDouble() ?? 0.0;
          final _y = (k['y'] as num?)?.toDouble() ?? 0.0;
          double scaleW, scaleH, x, y;
          if (screenH / screenW > previewH / previewW) {
            scaleW = screenH / previewH * previewW;
            scaleH = screenH;
            final difW = (scaleW - screenW) / scaleW;
            x = (_x - difW / 2) * scaleW;
            y = _y * scaleH;
          } else {
            scaleH = screenW / previewW * previewH;
            scaleW = screenW;
            final difH = (scaleH - screenH) / scaleH;
            x = _x * scaleW;
            y = (_y - difH / 2) * scaleH;
          }
          return Positioned(
            left: x - 6,
            top: y - 6,
            width: 12,
            height: 12,
            child: const DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: Color.fromRGBO(37, 213, 253, 1.0)),
            ),
          );
        }).toList();

        lists.addAll(list);
      }
      return lists;
    }

    return Stack(
      children: model == mobilenet
          ? <Widget>[] // classification handled in UI
          : model == posenet
              ? _renderKeypoints()
              : _renderBoxes(),
    );
  }
}
