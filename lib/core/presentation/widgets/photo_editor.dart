import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/core/presentation/widgets/app_bar_save_button.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Takes or chooses a photo and lets the user frame it. Null when they back
/// out of either. The result is a temporary file.
Future<String?> pickAndFramePhoto(
  BuildContext context,
  ImageSource source,
) async {
  final navigator = Navigator.of(context);
  final picked = await ImagePicker().pickImage(source: source);
  if (picked == null) return null;
  final framed = await navigator.push<String>(
    MaterialPageRoute(builder: (_) => PhotoEditorScreen(path: picked.path)),
  );
  // The picker's own copy is not needed any more.
  await _discard(picked.path);
  return framed;
}

/// Lets the user frame a photo they already have again.
Future<String?> reframePhoto(BuildContext context, String path) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => PhotoEditorScreen(path: path)),
    );

Future<void> discardFramed(String path) => _discard(path);

Future<void> _discard(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // Already gone, or not ours to delete.
  }
}

enum PhotoShape { square, wide, original }

/// Which part of [image] the frame shows: drawn at [scale] (screen points per
/// pixel, after [quarterTurns]) with its centre [offset] from the frame's.
Future<ui.Image> renderFrame(
  ui.Image image, {
  required Size frame,
  required double scale,
  required Offset offset,
  required int quarterTurns,
  int longestEdge = 1600,
}) {
  // No larger than the photo itself has detail for.
  final ratio = math.min(1 / scale, longestEdge / frame.longestSide);
  final width = math.max(1, (frame.width * ratio).round());
  final height = math.max(1, (frame.height * ratio).round());
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = const Color(0xFFFFFFFF),
    )
    ..scale(width / frame.width, height / frame.height)
    ..translate(frame.width / 2 + offset.dx, frame.height / 2 + offset.dy)
    ..rotate(quarterTurns * math.pi / 2)
    ..scale(scale);
  canvas.drawImage(
    image,
    Offset(-image.width / 2, -image.height / 2),
    Paint()..filterQuality = FilterQuality.high,
  );
  return recorder.endRecording().toImage(width, height);
}

/// Zoom, move, rotate and crop a photo. Pops the path of the framed copy.
class PhotoEditorScreen extends StatefulWidget {
  final String path;

  const PhotoEditorScreen({super.key, required this.path});

  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  ui.Image? _image;
  bool _failed = false;
  bool _saving = false;
  PhotoShape _shape = PhotoShape.square;
  int _turns = 0;

  /// 1 fills the frame; less shows the whole photo with a border.
  double _zoom = 1;
  Offset _offset = Offset.zero;
  double _zoomAtStart = 1;
  Offset _offsetAtStart = Offset.zero;
  Offset _focalAtStart = Offset.zero;
  Size _frame = Size.zero;

  static const _maxZoom = 6.0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      // Phone cameras give far more pixels than are kept, and decoding them
      // all can run a small phone out of memory.
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (w, h) {
          final shrink = math.max(w, h) / 2400;
          return shrink <= 1
              ? ui.TargetImageSize(width: w, height: h)
              : ui.TargetImageSize(
                  width: (w / shrink).round(),
                  height: (h / shrink).round(),
                );
        },
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) return frame.image.dispose();
      setState(() => _image = frame.image);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Size get _photo {
    final image = _image!;
    final size = Size(image.width.toDouble(), image.height.toDouble());
    return _turns.isOdd ? size.flipped : size;
  }

  double get _aspect => switch (_shape) {
    PhotoShape.square => 1,
    PhotoShape.wide => 4 / 3,
    PhotoShape.original => _photo.aspectRatio,
  };

  /// Screen points per pixel at which the photo fills the frame.
  double get _cover =>
      math.max(_frame.width / _photo.width, _frame.height / _photo.height);

  /// The zoom at which all of it fits.
  double get _minZoom =>
      math.min(_frame.width / _photo.width, _frame.height / _photo.height) /
      _cover;

  Offset _keptIn(Offset offset, double zoom) {
    final drawn = _photo * (_cover * zoom);
    final x = math.max(0.0, (drawn.width - _frame.width) / 2);
    final y = math.max(0.0, (drawn.height - _frame.height) / 2);
    return Offset(offset.dx.clamp(-x, x), offset.dy.clamp(-y, y));
  }

  void _setZoom(double zoom, {Offset? offset}) {
    final next = zoom.clamp(_minZoom, _maxZoom);
    setState(() {
      _offset = _keptIn(offset ?? _offset * (next / _zoom), next);
      _zoom = next;
    });
  }

  void _reset({int? turns, PhotoShape? shape}) => setState(() {
    _turns = turns ?? _turns;
    _shape = shape ?? _shape;
    _zoom = 1;
    _offset = Offset.zero;
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final result = await renderFrame(
        _image!,
        frame: _frame,
        scale: _cover * _zoom,
        offset: _offset,
        quarterTurns: _turns,
      );
      final data = await result.toByteData(format: ui.ImageByteFormat.png);
      result.dispose();
      final file = File(
        '${Directory.systemTemp.path}/framed_'
        '${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
      if (mounted) Navigator.of(context).pop(file.path);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).photoEditorError)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(s.photoEditorTitle),
        actions: [
          AppBarSaveButton(
            identifier: 'photo-editor-save',
            saving: _saving,
            onPressed: _image == null ? null : _save,
          ),
        ],
      ),
      body: SafeArea(
        child: _failed
            ? Center(child: Text(s.photoEditorError))
            : _image == null
            ? const Center(child: CircularProgressIndicator())
            : _editor(context, s),
      ),
    );
  }

  Widget _editor(BuildContext context, S s) => Column(
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final room = Size(
              math.max(1, constraints.maxWidth - 2 * Dimens.spacing16),
              math.max(1, constraints.maxHeight - 2 * Dimens.spacing16),
            );
            final width = math.min(room.width, room.height * _aspect);
            final frame = Size(width, width / _aspect);
            if (frame != _frame) {
              _offset = _frame.isEmpty
                  ? _offset
                  : _offset * (frame.width / _frame.width);
              _frame = frame;
              _zoom = _zoom.clamp(_minZoom, _maxZoom);
              _offset = _keptIn(_offset, _zoom);
            }
            return Center(
              child: Semantics(
                identifier: 'photo-editor-frame',
                image: true,
                label: s.photoEditorHint,
                child: GestureDetector(
                  onScaleStart: (d) {
                    _zoomAtStart = _zoom;
                    _offsetAtStart = _offset;
                    _focalAtStart = d.localFocalPoint;
                  },
                  onScaleUpdate: (d) {
                    final zoom = (_zoomAtStart * d.scale).clamp(
                      _minZoom,
                      _maxZoom,
                    );
                    // The point under the fingers stays under them.
                    final centre = _frame.center(Offset.zero);
                    final held =
                        (_focalAtStart - centre - _offsetAtStart) *
                        (zoom / _zoomAtStart);
                    _setZoom(zoom, offset: d.localFocalPoint - centre - held);
                  },
                  onDoubleTap: () => _setZoom(_zoom > 1.01 ? 1 : 2),
                  child: ClipRRect(
                    borderRadius: Dimens.borderRadiusM,
                    child: CustomPaint(
                      size: frame,
                      painter: _PhotoPainter(
                        image: _image!,
                        scale: _cover * _zoom,
                        offset: _offset,
                        quarterTurns: _turns,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing16),
        child: Row(
          children: [
            const Icon(Icons.zoom_out_rounded),
            Expanded(
              child: Semantics(
                identifier: 'photo-editor-zoom',
                child: Slider(
                  // The steps feel even when they multiply.
                  value: math.log(_zoom).clamp(
                    math.log(_frame.isEmpty ? 0.1 : _minZoom),
                    math.log(_maxZoom),
                  ),
                  min: math.log(_frame.isEmpty ? 0.1 : _minZoom),
                  max: math.log(_maxZoom),
                  onChanged: (v) => _setZoom(math.exp(v)),
                ),
              ),
            ),
            const Icon(Icons.zoom_in_rounded),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                identifier: 'photo-editor-shape',
                child: SegmentedButton<PhotoShape>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: PhotoShape.square,
                      label: Text(s.photoShapeSquare, textAlign: TextAlign.center),
                    ),
                    const ButtonSegment(
                      value: PhotoShape.wide,
                      label: Text('4:3', textAlign: TextAlign.center),
                    ),
                    ButtonSegment(
                      value: PhotoShape.original,
                      label: Text(s.photoShapeOriginal, textAlign: TextAlign.center),
                    ),
                  ],
                  selected: {_shape},
                  onSelectionChanged: (v) => _reset(shape: v.first),
                ),
              ),
            ),
            const SizedBox(width: Dimens.spacing8),
            Semantics(
              identifier: 'photo-editor-rotate',
              child: IconButton(
                tooltip: s.photoEditorRotate,
                icon: const Icon(Icons.rotate_right_rounded),
                onPressed: () => _reset(turns: (_turns + 1) % 4),
              ),
            ),
            Semantics(
              identifier: 'photo-editor-reset',
              child: IconButton(
                tooltip: s.photoEditorReset,
                icon: const Icon(Icons.restart_alt_rounded),
                onPressed: () => _reset(turns: 0),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _PhotoPainter extends CustomPainter {
  final ui.Image image;
  final double scale;
  final Offset offset;
  final int quarterTurns;

  const _PhotoPainter({
    required this.image,
    required this.scale,
    required this.offset,
    required this.quarterTurns,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFFFFFF))
      ..translate(size.width / 2 + offset.dx, size.height / 2 + offset.dy)
      ..rotate(quarterTurns * math.pi / 2)
      ..scale(scale)
      ..drawImage(
        image,
        Offset(-image.width / 2, -image.height / 2),
        Paint()..filterQuality = FilterQuality.medium,
      );
  }

  @override
  bool shouldRepaint(_PhotoPainter old) =>
      old.image != image ||
      old.scale != scale ||
      old.offset != offset ||
      old.quarterTurns != quarterTurns;
}
