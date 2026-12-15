import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../services/lbank_kline_service.dart';
import '../models/lbank_chart_drawing.dart';
import '../models/lbank_fibonacci_profile.dart';
import '../services/lbank_chart_drawing_store.dart';
import '../services/lbank_fibonacci_profile_store.dart';

class LBankCandlestickChart extends StatefulWidget {
  const LBankCandlestickChart({
    super.key,
    required this.symbol,
    this.expanded = false,
    this.candleLoader,
    this.drawingScope = '',
    this.initialInterval = '1m',
  });

  final String symbol;
  final bool expanded;
  final Future<List<LBankKline>> Function(String symbol, String interval)? candleLoader;
  final String drawingScope;
  final String initialInterval;

  @override
  State<LBankCandlestickChart> createState() =>
      _LBankCandlestickChartState();
}

enum _DrawingDragMode { none, move, anchor }

class _LBankCandlestickChartState extends State<LBankCandlestickChart> {
  static const List<String> _intervals = [
    '1m',
    '5m',
    '15m',
    '1h',
    '4h',
    '1d',
  ];

  final LBankKlineService _service = LBankKlineService();
  final LBankChartDrawingStore _drawingStore = LBankChartDrawingStore();
  final LBankFibonacciProfileStore _fibonacciProfileStore = LBankFibonacciProfileStore();
  StreamSubscription<List<LBankKline>>? _subscription;
  List<LBankKline> _candles = const [];
  String _interval = '1m';
  String? _error;
  bool _loading = true;
  int _visibleCount = 70;
  int _panOffset = 0;
  int _scaleStartCount = 70;
  Offset? _crosshair;
  bool _crosshairEnabled = true;
  bool _priceAxisDragging = false;
  bool _chartPanDragging = false;
  double _priceScale = 1.0;
  double _priceOffset = 0.0;
  bool _rulerEnabled = false;
  Offset? _rulerStart;
  Offset? _rulerEnd;
  double _chartWidth = 1;
  LBankDrawingType? _activeTool;
  List<LBankChartDrawing> _drawings = [];
  String? _selectedDrawingId;
  Offset? _drawingStart;
  Offset? _drawingEnd;
  final List<Offset> _trianglePoints = [];
  final List<Offset> _channelPoints = [];
  Timer? _toolTapTimer;
  int _toolTapCount = 0;
  Timer? _textTapTimer;
  int _textTapCount = 0;
  String _pendingText = 'متن';
  // Text labels are stored in market coordinates and remain editable after reload.
  List<double> _fibRetracementLevels = const [0, 0.236, 0.382, 0.5, 0.618, 0.786, 1];
  List<double> _fibExtensionLevels = const [0, 0.618, 1, 1.272, 1.618, 2, 2.618, 3.618, 4.236];
  List<LBankFibonacciProfile> _fibProfiles = LBankFibonacciProfilesCodec.defaults();
  int _selectedFibProfile = 1;
  Size _chartSize = Size.zero;
  _DrawingDragMode _drawingDragMode = _DrawingDragMode.none;
  LBankChartPoint? _drawingDragOrigin;
  List<LBankChartPoint> _drawingOriginalAnchors = const [];
  int _drawingAnchorIndex = -1;

  void _onTextToolbarTap() {
    _textTapCount++;
    _textTapTimer?.cancel();
    if (_textTapCount >= 3) {
      _textTapCount = 0;
      _openTextEditor(initialText: _pendingText, activatePlacement: true);
      return;
    }
    _textTapTimer = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      _textTapCount = 0;
      setState(() {
        _activeTool = LBankDrawingType.text;
        _pendingText = 'متن';
        _drawingStart = null;
        _drawingEnd = null;
        _trianglePoints.clear();
        _rulerEnabled = false;
        _rulerStart = null;
        _rulerEnd = null;
      });
    });
  }

  Future<void> _openTextEditor({
    String initialText = 'متن',
    bool activatePlacement = false,
    String? drawingId,
  }) async {
    final controller = TextEditingController(text: initialText);
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ویرایش متن نمودار'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          minLines: 1,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(
            hintText: 'متن موردنظر را وارد کن',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || value == null || value.isEmpty) return;
    if (drawingId != null) {
      final index = _drawings.indexWhere((item) => item.id == drawingId);
      if (index < 0) return;
      setState(() => _drawings[index] = _drawings[index].copyWith(text: value));
      await _saveDrawings();
    } else {
      setState(() {
        _pendingText = value;
        if (activatePlacement) _activeTool = LBankDrawingType.text;
      });
    }
  }

  void _onDrawingToolbarTap() {
    _toolTapCount++;
    _toolTapTimer?.cancel();
    if (_toolTapCount >= 3) {
      _toolTapCount = 0;
      _openFibonacciSettings();
      return;
    }
    _toolTapTimer = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      _toolTapCount = 0;
      _showDrawingToolMenu();
    });
  }

  Future<void> _showDrawingToolMenu() async {
    final tool = await showMenu<LBankDrawingType>(
      context: context,
      position: const RelativeRect.fromLTRB(120, 80, 8, 0),
      items: const [
        PopupMenuItem(value: LBankDrawingType.trendLine, child: Text('خط روند')),
        PopupMenuItem(value: LBankDrawingType.horizontalLine, child: Text('خط افقی')),
        PopupMenuItem(value: LBankDrawingType.fibonacciRetracement, child: Text('فیبوناچی اصلاحی')),
        PopupMenuItem(value: LBankDrawingType.fibonacciTrendExtension, child: Text('فیبوناچی گسترشی')),
        PopupMenuItem(value: LBankDrawingType.fibonacciChannel, child: Text('کانال فیبوناچی')),
        PopupMenuItem(value: LBankDrawingType.longPosition, child: Text('موقعیت خرید')),
        PopupMenuItem(value: LBankDrawingType.shortPosition, child: Text('موقعیت فروش')),
        PopupMenuItem(value: LBankDrawingType.datePriceRange, child: Text('محدوده تاریخ و قیمت')),
        PopupMenuItem(value: LBankDrawingType.text, child: Text('متن')),
        PopupMenuItem(value: LBankDrawingType.triangle, child: Text('مثلث')),
      ],
    );
    if (tool == null || !mounted) return;
    setState(() {
      _activeTool = tool;
      _rulerEnabled = false;
      _rulerStart = null;
      _rulerEnd = null;
      _drawingStart = null;
      _drawingEnd = null;
      _trianglePoints.clear();
      _channelPoints.clear();
    });
  }

  Future<void> _openFibonacciSettings() async {
    final profiles = await _fibonacciProfileStore.load();
    if (!mounted) return;
    var selectedSlot = _selectedFibProfile;
    LBankFibonacciProfile selected() =>
        profiles.firstWhere((profile) => profile.slot == selectedSlot);
    final retracement = TextEditingController(
      text: selected().retracement.map((level) => level.value).join(', '),
    );
    final extension = TextEditingController(
      text: selected().extension.map((level) => level.value).join(', '),
    );
    Set<double> retracementEnabled = selected()
        .retracement.where((level) => level.enabled).map((level) => level.value).toSet();
    Set<double> extensionEnabled = selected()
        .extension.where((level) => level.enabled).map((level) => level.value).toSet();

    List<double>? parseLevels(String value) {
      final parts = value.split(',');
      if (parts.isEmpty) return null;
      final parsed = <double>[];
      for (final part in parts) {
        final number = double.tryParse(part.trim());
        if (number == null || !number.isFinite || parsed.contains(number)) return null;
        parsed.add(number);
      }
      return parsed;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('تنظیمات فیبوناچی'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('پروفایل ذخیره‌سازی'),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    value: selectedSlot,
                    decoration: const InputDecoration(labelText: 'شماره پروفایل'),
                    items: List.generate(
                      5,
                      (index) => DropdownMenuItem(
                        value: index + 1,
                        child: Text('پروفایل ${index + 1}'),
                      ),
                    ),
                    onChanged: (value) {
                      if (value == null) return;
                      selectedSlot = value;
                      final profile = selected();
                      retracement.text = profile.retracement.map((level) => level.value).join(', ');
                      extension.text = profile.extension.map((level) => level.value).join(', ');
                      retracementEnabled = profile.retracement
                          .where((level) => level.enabled).map((level) => level.value).toSet();
                      extensionEnabled = profile.extension
                          .where((level) => level.enabled).map((level) => level.value).toSet();
                      setDialogState(() {});
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text('سطوح فیبوناچی اصلاحی (Retracement)'),
                  TextField(
                    controller: retracement,
                    maxLines: 2,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: const InputDecoration(
                      hintText: 'مثلاً 0, 0.236, 0.382, 0.5, 0.618, 1',
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('فعال‌سازی سطوح اصلاحی'),
                  Wrap(
                    spacing: 4,
                    children: selected().retracement.map((level) => FilterChip(
                      label: Text(level.value.toString()),
                      selected: retracementEnabled.contains(level.value),
                      onSelected: (enabled) => setDialogState(() {
                        if (enabled) {
                          retracementEnabled.add(level.value);
                        } else {
                          retracementEnabled.remove(level.value);
                        }
                      }),
                    )).toList(),
                  ),
                  const Divider(height: 24),
                  const Text('سطوح فیبوناچی گسترشی (Trend-Based Extension)'),
                  TextField(
                    controller: extension,
                    maxLines: 2,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: const InputDecoration(
                      hintText: 'مثلاً 0, 0.618, 1, 1.272, 1.618, 2',
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('فعال‌سازی سطوح گسترشی'),
                  Wrap(
                    spacing: 4,
                    children: selected().extension.map((level) => FilterChip(
                      label: Text(level.value.toString()),
                      selected: extensionEnabled.contains(level.value),
                      onSelected: (enabled) => setDialogState(() {
                        if (enabled) {
                          extensionEnabled.add(level.value);
                        } else {
                          extensionEnabled.remove(level.value);
                        }
                      }),
                    )).toList(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'هر پروفایل تنظیمات مستقل دارد. سطوح خاموش‌شده ذخیره می‌شوند و هر زمان می‌توانی دوباره فعالشان کنی.',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () async {
                final retracementValues = parseLevels(retracement.text);
                final extensionValues = parseLevels(extension.text);
                if (retracementValues == null || extensionValues == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('سطوح باید اعداد معتبر و غیرتکراری باشند و با کاما جدا شوند.')),
                  );
                  return;
                }
                final updated = LBankFibonacciProfile(
                  slot: selectedSlot,
                  retracement: retracementValues.map((value) =>
                    LBankFibonacciLevel(
                      value: value,
                      enabled: retracementEnabled.contains(value) ||
                          !selected().retracement.any((old) => old.value == value),
                    )).toList(growable: false),
                  extension: extensionValues.map((value) =>
                    LBankFibonacciLevel(
                      value: value,
                      enabled: extensionEnabled.contains(value) ||
                          !selected().extension.any((old) => old.value == value),
                    )).toList(growable: false),
                );
                final updatedProfiles = profiles
                    .where((profile) => profile.slot != selectedSlot)
                    .toList()
                  ..add(updated);
                await _fibonacciProfileStore.save(updatedProfiles);
                if (!mounted) return;
                setState(() {
                  _fibProfiles = updatedProfiles..sort((a, b) => a.slot.compareTo(b.slot));
                  _selectedFibProfile = selectedSlot;
                  _fibRetracementLevels = updated.retracement
                      .where((level) => level.enabled).map((level) => level.value).toList();
                  _fibExtensionLevels = updated.extension
                      .where((level) => level.enabled).map((level) => level.value).toList();
                });
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('ذخیره پروفایل'),
            ),
          ],
        ),
      ),
    );
    retracement.dispose();
    extension.dispose();
  }

  int get _intervalDurationMs {
    switch (_interval) {
      case '1m': return 60 * 1000;
      case '5m': return 5 * 60 * 1000;
      case '15m': return 15 * 60 * 1000;
      case '1h': return 60 * 60 * 1000;
      case '4h': return 4 * 60 * 60 * 1000;
      case '1d': return 24 * 60 * 60 * 1000;
      default: return 60 * 1000;
    }
  }

  String get _symbol => widget.symbol.trim().toUpperCase().isEmpty
      ? 'GOLDUSDT'
      : widget.symbol.trim().toUpperCase();

  String get _drawingKey => widget.drawingScope.isEmpty
      ? _symbol
      : '${widget.drawingScope}|$_symbol';

  @override
  void initState() {
    super.initState();
    _interval = _intervals.contains(widget.initialInterval)
        ? widget.initialInterval
        : '1m';
    _subscription = _service.candlesStream.listen((candles) {
      if (!mounted) return;
      setState(() {
        _candles = candles;
        _loading = false;
        _error = null;
        if (_panOffset == 0) _crosshair = null;
      });
    });
    _load();
    _loadDrawings();
    _loadFibonacciLevels();
  }

  Future<void> _loadFibonacciLevels() async {
    final profiles = await _fibonacciProfileStore.load();
    if (!mounted) return;
    final profile = profiles.firstWhere((item) => item.slot == _selectedFibProfile);
    setState(() {
      _fibProfiles = profiles;
      _fibRetracementLevels = profile.retracement
          .where((level) => level.enabled).map((level) => level.value).toList();
      _fibExtensionLevels = profile.extension
          .where((level) => level.enabled).map((level) => level.value).toList();
    });
  }

  Future<void> _loadDrawings() async {
    final items = await _drawingStore.load(symbol: _drawingKey, interval: _interval);
    if (!mounted) return;
    setState(() => _drawings = items);
  }

  Future<void> _saveDrawings() async {
    await _drawingStore.save(symbol: _drawingKey, interval: _interval, drawings: _drawings);
  }

  @override
  void didUpdateWidget(covariant LBankCandlestickChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbol.trim().toUpperCase() != _symbol ||
        oldWidget.drawingScope != widget.drawingScope) {
      _panOffset = 0;
      _crosshair = null;
      _selectedDrawingId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _load();
          _loadDrawings();
        }
      });
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _candles = const [];
      _panOffset = 0;
      _crosshair = null;
    });
    try {
      final loader = widget.candleLoader;
      if (loader != null) {
        final candles = await loader(_symbol, _interval);
        if (!mounted) return;
        setState(() {
          _candles = candles;
          _loading = false;
          _error = candles.isEmpty ? 'برای این نماد کندل معتبری دریافت نشد.' : null;
          if (_panOffset == 0) _crosshair = null;
        });
      } else {
        await _service.connect(symbol: _symbol, interval: _interval);
        if (mounted && _candles.isEmpty) {
          setState(() => _loading = false);
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _changeInterval(String value) async {
    if (_interval == value) return;
    setState(() {
      _interval = value;
      _visibleCount = 70;
      _panOffset = 0;
      _priceScale = 1.0;
      _priceOffset = 0.0;
      _crosshair = null;
    });
    await _load();
    await _loadDrawings();
  }

  void _onScaleStart(ScaleStartDetails details) {
    // Dragging the right price scale changes the vertical price zoom.
    if (_activeTool == null && !_rulerEnabled && details.pointerCount == 1 &&
        _chartSize != Size.zero && details.localFocalPoint.dx >= _chartSize.width - 66) {
      _priceAxisDragging = true;
      return;
    }
    // Triangle is tap-sequenced (three independent taps), not a drag gesture.
    if (_activeTool == LBankDrawingType.triangle ||
        _activeTool == LBankDrawingType.text ||
        _activeTool == LBankDrawingType.fibonacciChannel) return;
    if (_activeTool != null && details.pointerCount == 1) {
      setState(() {
        _drawingStart = details.localFocalPoint;
        _drawingEnd = details.localFocalPoint;
      });
      return;
    }
    if (_rulerEnabled) {
      if (details.pointerCount == 1) setState(() {
        _rulerStart = details.localFocalPoint;
        _rulerEnd = details.localFocalPoint;
        _crosshair = null;
      });
      return;
    }
    if (details.pointerCount == 1 && _chartSize != Size.zero) {
      final point = details.localFocalPoint;
      final selectedIndex = _drawings.indexWhere((item) => item.id == _selectedDrawingId);
      if (selectedIndex >= 0) {
        final selected = _drawings[selectedIndex];
        final endpoint = _selectedEndpointAt(point, selected, _chartSize);
        if (endpoint != null) {
          _drawingDragMode = _DrawingDragMode.anchor;
          _drawingAnchorIndex = endpoint;
          _drawingOriginalAnchors = List<LBankChartPoint>.from(selected.anchors);
          _drawingDragOrigin = _screenToMarketPoint(point, _chartSize);
          return;
        }
      }
      final hit = _drawingAt(point, _chartSize);
      if (hit != null) {
        final index = _drawings.indexWhere((item) => item.id == hit);
        if (index >= 0 && !_drawings[index].locked) {
          setState(() => _selectedDrawingId = hit);
          _drawingDragMode = _DrawingDragMode.move;
          _drawingOriginalAnchors = List<LBankChartPoint>.from(_drawings[index].anchors);
          _drawingDragOrigin = _screenToMarketPoint(point, _chartSize);
          return;
        }
      }
      if (hit == null && _selectedDrawingId != null) {
        setState(() => _selectedDrawingId = null);
      }
      if (hit == null) _chartPanDragging = true;
    }
    _scaleStartCount = _visibleCount;
    _crosshair = _crosshairEnabled ? details.localFocalPoint : null;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_candles.isEmpty) return;
    if (_priceAxisDragging && details.pointerCount == 1) {
      final candleHeight = math.max(1.0, (_chartSize.height - 28) * 0.77);
      setState(() {
        _priceScale = (_priceScale * math.exp(-details.focalPointDelta.dy / candleHeight * 2))
            .clamp(0.25, 8.0).toDouble();
      });
      return;
    }
    if (_activeTool == LBankDrawingType.triangle ||
        _activeTool == LBankDrawingType.text ||
        _activeTool == LBankDrawingType.fibonacciChannel) return;
    if (_activeTool != null) {
      if (details.pointerCount == 1) {
        setState(() => _drawingEnd = details.localFocalPoint);
      }
      return;
    }
    if (_rulerEnabled) {
      if (details.pointerCount == 1) {
        setState(() => _rulerEnd = details.localFocalPoint);
      }
      return;
    }
    if (_chartPanDragging && details.pointerCount == 1) {
      final maxPanOffset = math.max(0, _candles.length - _visibleCount).toInt();
      final end = _panOffset < 0 ? _candles.length :
          math.max(0, _candles.length - math.min(_panOffset, maxPanOffset)).toInt();
      final start = math.max(0, end - _visibleCount).toInt();
      final visible = _candles.sublist(start, end);
      final priceRange = visible.isEmpty ? 0.0 :
          visible.map((c) => c.high).reduce(math.max) - visible.map((c) => c.low).reduce(math.min);
      final candleHeight = math.max(1.0, (_chartSize.height - 28) * 0.77);
      final horizontalShift = (details.focalPointDelta.dx / math.max(1, _chartWidth) * _visibleCount).round();
      setState(() {
        _panOffset = (_panOffset + horizontalShift).clamp(
          -(_visibleCount + 20),
          math.max(0, _candles.length - _visibleCount) + _visibleCount + 20,
        ).toInt();
        if (priceRange > 0) _priceOffset += details.focalPointDelta.dy * priceRange / candleHeight;
        _crosshair = _crosshairEnabled ? details.localFocalPoint : null;
      });
      return;
    }
    if (_drawingDragMode != _DrawingDragMode.none && details.pointerCount == 1) {
      final currentPoint = _screenToMarketPoint(details.localFocalPoint, _chartSize);
      final origin = _drawingDragOrigin;
      final selectedIndex = _drawings.indexWhere((item) => item.id == _selectedDrawingId);
      if (currentPoint == null || origin == null || selectedIndex < 0) return;
      final deltaTime = currentPoint.timeMs - origin.timeMs;
      final deltaPrice = currentPoint.price - origin.price;
      final original = _drawingOriginalAnchors;
      final selectedDrawing = _drawings[selectedIndex];
      final isPositionDrawing =
          selectedDrawing.type == LBankDrawingType.longPosition ||
          selectedDrawing.type == LBankDrawingType.shortPosition;
      final updatedAnchors = List<LBankChartPoint>.generate(original.length, (index) {
        if (_drawingDragMode == _DrawingDragMode.anchor &&
            index != _drawingAnchorIndex) {
          return original[index];
        }
        return LBankChartPoint(
          // Position handles represent horizontal price levels. Dragging one
          // changes its price only; moving the whole drawing shifts time too.
          timeMs: _drawingDragMode == _DrawingDragMode.anchor && isPositionDrawing
              ? original[index].timeMs
              : original[index].timeMs + deltaTime,
          price: original[index].price + deltaPrice,
        );
      }, growable: false);
      setState(() {
        final drawing = _drawings[selectedIndex];
        _drawings[selectedIndex] = drawing.copyWith(anchors: updatedAnchors);
      });
      return;
    }
    setState(() {
      if (details.pointerCount > 1) {
        _visibleCount = (_scaleStartCount / details.scale)
            .round()
            .clamp(25, 180)
            .toInt();
      } else {
        final shift = (details.focalPointDelta.dx /
                math.max(1, _chartWidth) *
                _visibleCount)
            .round();
        _panOffset = (_panOffset + shift).clamp(
          -(_visibleCount + 20),
          math.max(0, _candles.length - _visibleCount) + _visibleCount + 20,
        ).toInt();
      }
      _crosshair = _crosshairEnabled ? details.localFocalPoint : null;
    });
  }

  int? _selectedEndpointAt(
    Offset position,
    LBankChartDrawing drawing,
    Size size,
  ) {
    final points = _drawingScreenPoints(drawing, size);
    for (var index = 0; index < points.length; index++) {
      if ((position - points[index]).distance <= 20) return index;
    }
    return null;
  }

  List<Offset> _drawingScreenPoints(LBankChartDrawing drawing, Size size) {
    if (_candles.isEmpty || drawing.anchors.isEmpty || size.width <= 0) return const [];
    const leftPad = 5.0, rightAxis = 66.0, topPad = 8.0, bottomPad = 20.0;
    final plotWidth = size.width - rightAxis - leftPad;
    final candleHeight = (size.height - topPad - bottomPad) * 0.77;
    final maxPanOffset = math.max(0, _candles.length - _visibleCount).toInt();
    final end = _panOffset < 0 ? _candles.length :
        math.max(0, _candles.length - math.min(_panOffset, maxPanOffset)).toInt();
    final start = math.max(0, end - _visibleCount).toInt();
    final visible = _candles.sublist(start, end);
    final leadingEmptySlots = math.max(0, _panOffset - maxPanOffset).toInt();
    final trailingEmptySlots = math.max(0, -_panOffset).toInt();
    if (visible.isEmpty || plotWidth <= 0 || candleHeight <= 0) return const [];
    var low = visible.map((c) => c.low).reduce(math.min);
    var high = visible.map((c) => c.high).reduce(math.max);
    if (high <= low) high = low + math.max(0.00000001, low.abs() * 0.004);
    final padding = (high - low) * 0.08;
    low -= padding;
    high += padding;
    final center = (high + low) / 2;
    final scaledHalfRange = (high - low) / (2 * _priceScale);
    low = center - scaledHalfRange + _priceOffset;
    high = center + scaledHalfRange + _priceOffset;
    final slot = plotWidth / (_visibleCount + 20 + leadingEmptySlots + trailingEmptySlots);
    return drawing.anchors.map((point) {
      final index = visible.indexWhere((c) => c.time.millisecondsSinceEpoch >= point.timeMs);
      final candleIndex = index < 0
          ? visible.length - 1 + ((point.timeMs - visible.last.time.millisecondsSinceEpoch) / _intervalDurationMs).round()
          : index;
      final x = leftPad + slot * (candleIndex + leadingEmptySlots - trailingEmptySlots + 0.5);
      final y = topPad + (high - point.price) / (high - low) * candleHeight;
      return Offset(x, y);
    }).toList(growable: false);
  }

  void _placeTextAt(Offset screenPoint, Size size) {
    final anchor = _screenToMarketPoint(screenPoint, size);
    if (anchor == null) return;
    final drawing = LBankChartDrawing(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: LBankDrawingType.text,
      anchors: [anchor],
      text: _pendingText.trim().isEmpty ? 'متن' : _pendingText.trim(),
    );
    setState(() {
      _drawings = [..._drawings, drawing];
      _selectedDrawingId = drawing.id;
      _activeTool = null;
      _drawingStart = null;
      _drawingEnd = null;
      _pendingText = 'متن';
    });
    _saveDrawings();
  }

  void _handleFibonacciChannelTap(Offset screenPoint, Size size) {
    final point = _screenToMarketPoint(screenPoint, size);
    if (point == null) return;
    if (_channelPoints.length < 2) {
      setState(() => _channelPoints.add(screenPoint));
      return;
    }
    final anchors = <LBankChartPoint>[
      ..._channelPoints
          .map((item) => _screenToMarketPoint(item, size))
          .whereType<LBankChartPoint>(),
      point,
    ];
    if (anchors.length != 3) return;
    final profile = _fibProfiles.firstWhere(
      (item) => item.slot == _selectedFibProfile,
      orElse: () => _fibProfiles.first,
    );
    final levels = profile.retracement
        .where((item) => item.enabled)
        .map((item) => item.value)
        .toList(growable: false);
    final drawing = LBankChartDrawing(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: LBankDrawingType.fibonacciChannel,
      anchors: anchors,
      fibonacciProfileSlot: profile.slot,
      fibonacciLevels: levels,
    );
    setState(() {
      _drawings = [..._drawings, drawing];
      _selectedDrawingId = drawing.id;
      _channelPoints.clear();
      _activeTool = null;
    });
    _saveDrawings();
  }

  void _handleTriangleTap(Offset screenPoint, Size size) {
    final marketPoint = _screenToMarketPoint(screenPoint, size);
    if (marketPoint == null) return;

    if (_trianglePoints.length < 2) {
      setState(() => _trianglePoints.add(screenPoint));
      return;
    }

    final screenPoints = <Offset>[
      ..._trianglePoints,
      screenPoint,
    ];
    final anchors = screenPoints
        .map((point) => _screenToMarketPoint(point, size))
        .whereType<LBankChartPoint>()
        .toList(growable: false);
    if (anchors.length != 3) return;

    final drawing = LBankChartDrawing(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: LBankDrawingType.triangle,
      anchors: anchors,
    );
    setState(() {
      _drawings = [..._drawings, drawing];
      _selectedDrawingId = drawing.id;
      _trianglePoints.clear();
      _activeTool = null;
      _drawingStart = null;
      _drawingEnd = null;
    });
    _saveDrawings();
  }

  void _finishDrawing(Size size) {
    if (_activeTool == null || _drawingStart == null || _drawingEnd == null || size.isEmpty) return;
    final start = _screenToMarketPoint(_drawingStart!, size);
    final end = _screenToMarketPoint(_drawingEnd!, size);
    if (start == null || end == null) return;
    final isFibonacci = _activeTool == LBankDrawingType.fibonacciRetracement ||
        _activeTool == LBankDrawingType.fibonacciTrendExtension;
    final selectedLevels = _activeTool == LBankDrawingType.fibonacciRetracement
        ? _fibRetracementLevels
        : _fibExtensionLevels;
    final isLongShort = _activeTool == LBankDrawingType.longPosition ||
        _activeTool == LBankDrawingType.shortPosition;
    final isLong = _activeTool == LBankDrawingType.longPosition;
    final anchors = isLongShort
        ? <LBankChartPoint>[
            start,
            LBankChartPoint(
              timeMs: start.timeMs,
              price: start.price * (isLong ? 0.995 : 1.005),
            ),
            LBankChartPoint(
              timeMs: start.timeMs,
              price: start.price * (isLong ? 1.01 : 0.99),
            ),
          ]
        : <LBankChartPoint>[start, end];
    final drawing = LBankChartDrawing(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: _activeTool!,
      anchors: anchors,
      style: _activeTool == LBankDrawingType.datePriceRange
          ? const LBankDrawingStyle(autoDirectionColor: true)
          : const LBankDrawingStyle(),
      fibonacciProfileSlot: isFibonacci ? _selectedFibProfile : null,
      fibonacciLevels: isFibonacci ? List<double>.from(selectedLevels) : const [],
    );
    setState(() {
      _drawings = [..._drawings, drawing];
      _selectedDrawingId = drawing.id;
      _drawingStart = null;
      _drawingEnd = null;
      _activeTool = null;
    });
    _saveDrawings();
  }

  LBankChartPoint? _screenToMarketPoint(Offset point, Size size) {
    if (_candles.isEmpty || size.width <= 0 || size.height <= 0) return null;
    const leftPad = 5.0, rightAxis = 66.0, topPad = 8.0, bottomPad = 20.0;
    final plotWidth = size.width - rightAxis - leftPad;
    final candleHeight = (size.height - topPad - bottomPad) * 0.77;
    final maxPanOffset = math.max(0, _candles.length - _visibleCount).toInt();
    final end = _panOffset < 0 ? _candles.length :
        math.max(0, _candles.length - math.min(_panOffset, maxPanOffset)).toInt();
    final start = math.max(0, end - _visibleCount).toInt();
    final visible = _candles.sublist(start, end);
    final leadingEmptySlots = math.max(0, _panOffset - maxPanOffset).toInt();
    final trailingEmptySlots = math.max(0, -_panOffset).toInt();
    if (visible.isEmpty || plotWidth <= 0 || candleHeight <= 0) return null;
    var minPrice = visible.map((c) => c.low).reduce(math.min);
    var maxPrice = visible.map((c) => c.high).reduce(math.max);
    if (maxPrice <= minPrice) {
      final delta = math.max(0.00000001, maxPrice.abs() * 0.002);
      minPrice -= delta;
      maxPrice += delta;
    }
    final padding = (maxPrice - minPrice) * 0.08;
    minPrice -= padding;
    maxPrice += padding;
    final center = (maxPrice + minPrice) / 2;
    final scaledHalfRange = (maxPrice - minPrice) / (2 * _priceScale);
    minPrice = center - scaledHalfRange + _priceOffset;
    maxPrice = center + scaledHalfRange + _priceOffset;
    final price = maxPrice - (point.dy - topPad) / candleHeight * (maxPrice - minPrice);
    final slot = plotWidth / (_visibleCount + 20 + leadingEmptySlots + trailingEmptySlots);
    final index = ((point.dx - leftPad) / slot - leadingEmptySlots + trailingEmptySlots).floor();
    final time = index < 0
        ? visible.first.time.millisecondsSinceEpoch + index * _intervalDurationMs
        : index < visible.length
            ? visible[index].time.millisecondsSinceEpoch
            : visible.last.time.millisecondsSinceEpoch + (index - visible.length + 1) * _intervalDurationMs;
    return LBankChartPoint(timeMs: time, price: price);
  }

  String? _drawingAt(Offset position, Size size) {
    if (_drawings.isEmpty || _candles.isEmpty) return null;
    const leftPad = 5.0, rightAxis = 66.0, topPad = 8.0, bottomPad = 20.0;
    final plotWidth = size.width - rightAxis - leftPad;
    final candleHeight = (size.height - topPad - bottomPad) * 0.77;
    final maxPanOffset = math.max(0, _candles.length - _visibleCount).toInt();
    final end = _panOffset < 0 ? _candles.length :
        math.max(0, _candles.length - math.min(_panOffset, maxPanOffset)).toInt();
    final start = math.max(0, end - _visibleCount).toInt();
    final visible = _candles.sublist(start, end);
    final leadingEmptySlots = math.max(0, _panOffset - maxPanOffset).toInt();
    final trailingEmptySlots = math.max(0, -_panOffset).toInt();
    if (visible.isEmpty || plotWidth <= 0) return null;
    var low = visible.map((c) => c.low).reduce(math.min);
    var high = visible.map((c) => c.high).reduce(math.max);
    if (high <= low) high = low + math.max(0.00000001, low.abs() * 0.004);
    final padding = (high - low) * 0.08;
    low -= padding;
    high += padding;
    final center = (high + low) / 2;
    final scaledHalfRange = (high - low) / (2 * _priceScale);
    low = center - scaledHalfRange + _priceOffset;
    high = center + scaledHalfRange + _priceOffset;
    final slot = plotWidth / (_visibleCount + 20 + leadingEmptySlots + trailingEmptySlots);
    Offset project(LBankChartPoint p) {
      final idx = visible.indexWhere((c) => c.time.millisecondsSinceEpoch >= p.timeMs);
      final i = idx < 0
          ? visible.length - 1 + ((p.timeMs - visible.last.time.millisecondsSinceEpoch) / _intervalDurationMs).round()
          : idx;
      final x = leftPad + slot * (i + leadingEmptySlots - trailingEmptySlots + 0.5);
      final y = topPad + (high - p.price) / (high - low) * candleHeight;
      return Offset(x, y);
    }
    for (final drawing in _drawings.reversed) {
      if (!drawing.visible || drawing.anchors.length < 2) continue;
      final points = drawing.anchors.map(project).toList(growable: false);
      if (drawing.type == LBankDrawingType.longPosition ||
          drawing.type == LBankDrawingType.shortPosition) {
        if (points.length < 3) continue;
        final top = points.map((p) => p.dy).reduce(math.min);
        final bottom = points.map((p) => p.dy).reduce(math.max);
        final left = points.first.dx - 18;
        final right = points.first.dx + 126;
        if (position.dx >= left && position.dx <= right &&
            position.dy >= top - 18 && position.dy <= bottom + 18) {
          return drawing.id;
        }
        if (points.any((p) => (position - p).distance < 20)) return drawing.id;
        continue;
      }
      final a = points.first, b = points.last;
      final bounds = drawing.type == LBankDrawingType.triangle
          ? Rect.fromLTRB(
              points.map((p) => p.dx).reduce(math.min),
              points.map((p) => p.dy).reduce(math.min),
              points.map((p) => p.dx).reduce(math.max),
              points.map((p) => p.dy).reduce(math.max),
            )
          : Rect.fromPoints(a, b);
      final rect = bounds.inflate(16);
      if (rect.contains(position) ||
          points.any((p) => (position - p).distance < 18)) {
        return drawing.id;
      }
    }
    return null;
  }

  Future<void> _editSelectedDrawing() async {
    final id = _selectedDrawingId;
    if (id == null) return;
    final index = _drawings.indexWhere((d) => d.id == id);
    if (index < 0) return;
    final current = _drawings[index];
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(children: [
          if (current.type == LBankDrawingType.text)
            ListTile(leading: const Icon(Icons.edit), title: const Text('ویرایش نوشته'), onTap: () => Navigator.pop(context, 'text')),
          ListTile(leading: const Icon(Icons.palette), title: const Text('تغییر رنگ'), onTap: () => Navigator.pop(context, 'color')),
          ListTile(leading: const Icon(Icons.line_weight), title: const Text('تغییر ضخامت'), onTap: () => Navigator.pop(context, 'width')),
          if (current.type == LBankDrawingType.fibonacciChannel) ...[
            ListTile(
              leading: Icon(current.style.extendLeft ? Icons.check_box : Icons.check_box_outline_blank),
              title: Text(current.style.extendLeft ? 'غیرفعال‌کردن گسترش به چپ' : 'گسترش کانال به چپ'),
              onTap: () => Navigator.pop(context, 'extendLeft'),
            ),
            ListTile(
              leading: Icon(current.style.extendRight ? Icons.check_box : Icons.check_box_outline_blank),
              title: Text(current.style.extendRight ? 'غیرفعال‌کردن گسترش به راست' : 'گسترش کانال به راست'),
              onTap: () => Navigator.pop(context, 'extendRight'),
            ),
          ],
          ListTile(leading: const Icon(Icons.delete_outline), title: const Text('حذف ترسیم'), onTap: () => Navigator.pop(context, 'delete')),
          ListTile(leading: const Icon(Icons.close), title: const Text('لغو انتخاب'), onTap: () => Navigator.pop(context, 'close')),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'text' && current.type == LBankDrawingType.text) {
      await _openTextEditor(
        initialText: current.text,
        drawingId: current.id,
      );
    } else if (action == 'delete') {
      setState(() {
        _drawings = _drawings.where((d) => d.id != id).toList();
        _selectedDrawingId = null;
      });
      await _saveDrawings();
    } else if (action == 'extendLeft' || action == 'extendRight') {
      final style = action == 'extendLeft'
          ? current.style.copyWith(extendLeft: !current.style.extendLeft)
          : current.style.copyWith(extendRight: !current.style.extendRight);
      setState(() => _drawings[index] = current.copyWith(style: style));
      await _saveDrawings();
    } else if (action == 'color' || action == 'width') {
      final style = action == 'color'
          ? current.style.copyWith(
              colorValue: current.style.colorValue == 0xFFFFB74D ? 0xFF42A5F5 : 0xFFFFB74D,
              autoDirectionColor: false,
            )
          : current.style.copyWith(strokeWidth: current.style.strokeWidth >= 4 ? 1.5 : current.style.strokeWidth + 0.5);
      setState(() {
        _drawings[index] = current.copyWith(style: style);
      });
      await _saveDrawings();
    } else {
      setState(() => _selectedDrawingId = null);
    }
  }

  Future<void> _openFullScreen(BuildContext context) async {
    await showDialog<void>(
      context: context,
      useSafeArea: false,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog.fullscreen(
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton(
                  tooltip: 'خروج از تمام‌صفحه',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: const Icon(Icons.fullscreen_exit),
                ),
              ),
              Expanded(
                child: LBankCandlestickChart(symbol: _symbol, expanded: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleRuler() {
    setState(() {
      _rulerEnabled = !_rulerEnabled;
      _rulerStart = null;
      _rulerEnd = null;
      _crosshair = null;
    });
  }

  void _resetView() {
    setState(() {
      _visibleCount = 70;
      _panOffset = 0;
      _priceScale = 1.0;
      _priceOffset = 0.0;
      _crosshair = null;
      _rulerStart = null;
      _rulerEnd = null;
    });
  }

  @override
  void dispose() {
    _toolTapTimer?.cancel();
    _textTapTimer?.cancel();
    _subscription?.cancel();
    _service.dispose();
    super.dispose();
  }

  Widget _buildChartSurface(ThemeData theme) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _chartWidth = constraints.maxWidth;
        _chartSize = constraints.biggest;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          onScaleEnd: (_) {
            _priceAxisDragging = false;
            _chartPanDragging = false;
            if (_activeTool != null &&
                _activeTool != LBankDrawingType.triangle) {
              _finishDrawing(constraints.biggest);
            } else if (_drawingDragMode != _DrawingDragMode.none) {
              _drawingDragMode = _DrawingDragMode.none;
              _drawingDragOrigin = null;
              _drawingOriginalAnchors = const [];
              _saveDrawings();
            }
            if (mounted) setState(() {});
          },
          onTapUp: (details) {
            if (_activeTool == LBankDrawingType.text) {
              _placeTextAt(details.localPosition, constraints.biggest);
            } else if (_activeTool == LBankDrawingType.fibonacciChannel) {
              _handleFibonacciChannelTap(details.localPosition, constraints.biggest);
            } else if (_activeTool == LBankDrawingType.triangle) {
              _handleTriangleTap(details.localPosition, constraints.biggest);
            } else if (_activeTool == LBankDrawingType.longPosition ||
                _activeTool == LBankDrawingType.shortPosition) {
              // Position tools are tap-to-place: the first tap fixes Entry,
              // then the initial SL/TP offsets are generated automatically.
              _drawingStart = details.localPosition;
              _drawingEnd = details.localPosition;
              _finishDrawing(constraints.biggest);
            } else if (_activeTool == null && !_rulerEnabled) {
              final hit = _drawingAt(details.localPosition, constraints.biggest);
              setState(() {
                _selectedDrawingId = hit;
                _crosshair = _crosshairEnabled ? details.localPosition : null;
              });
            }
          },
          child: CustomPaint(
            size: Size.infinite,
            painter: _LBankCandlePainter(
              candles: _candles,
              visibleCount: _visibleCount,
              panOffset: _panOffset,
              crosshair: _crosshair,
              crosshairEnabled: _crosshairEnabled,
              priceScale: _priceScale,
              priceOffset: _priceOffset,
              rulerStart: _rulerStart,
              rulerEnd: _rulerEnd,
              drawings: _drawings,
              selectedDrawingId: _selectedDrawingId,
              draftStart: _drawingStart,
              draftEnd: _drawingEnd,
              draftTrianglePoints: _trianglePoints,
              draftChannelPoints: _channelPoints,
              activeTool: _activeTool,
              fibRetracementLevels: _fibRetracementLevels,
              fibExtensionLevels: _fibExtensionLevels,
              textColor: theme.colorScheme.onSurface,
              gridColor: theme.dividerColor.withValues(alpha: 0.55),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.candlestick_chart, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'LBank Futures  •  $_symbol',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  _loading
                      ? Icons.sync
                      : (_error == null ? Icons.circle : Icons.error_outline),
                  size: 10,
                  color: _error == null
                      ? Colors.green
                      : theme.colorScheme.error,
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'نمایش تمام‌صفحه نمودار',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _openFullScreen(context),
                  icon: const Icon(Icons.fullscreen, size: 20),
                ),
                IconButton(
                  tooltip: 'بارگذاری مجدد',
                  visualDensity: VisualDensity.compact,
                  onPressed: _load,
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ],
            ),
            SizedBox(
              height: 34,
              child: Row(
                children: [
                  for (final interval in _intervals)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(5),
                          onTap: () => _changeInterval(interval),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _interval == interval
                                  ? theme.colorScheme.primary
                                      .withValues(alpha: 0.16)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              interval,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: _interval == interval
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: _interval == interval
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 34,
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                IconButton(tooltip: 'ابزار متن', visualDensity: VisualDensity.compact,
                  onPressed: _onTextToolbarTap,
                  icon: Icon(Icons.text_fields, size: 19,
                    color: _activeTool == LBankDrawingType.text ? theme.colorScheme.primary : null)),
                IconButton(tooltip: 'ابزارهای ترسیم', visualDensity: VisualDensity.compact,
                  onPressed: _onDrawingToolbarTap,
                  icon: Icon(Icons.draw, size: 19,
                    color: _activeTool != null ? theme.colorScheme.primary : null)),
                if (_selectedDrawingId != null)
                  IconButton(tooltip: 'ویرایش ترسیم انتخاب‌شده', visualDensity: VisualDensity.compact,
                    onPressed: _editSelectedDrawing, icon: const Icon(Icons.tune, size: 17)),
                if (_activeTool != null)
                  IconButton(tooltip: 'لغو ابزار ترسیم', visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _activeTool = null; _drawingStart = null; _drawingEnd = null;
                      _trianglePoints.clear(); _channelPoints.clear(); _pendingText = 'متن';
                    }), icon: const Icon(Icons.close, size: 17)),
                IconButton(tooltip: _rulerEnabled ? 'غیرفعال‌کردن خط‌کش' : 'فعال‌کردن خط‌کش',
                  visualDensity: VisualDensity.compact, onPressed: _toggleRuler,
                  icon: const Icon(Icons.straighten, size: 18)),
                IconButton(tooltip: _crosshairEnabled ? 'خاموش‌کردن Crosshair' : 'روشن‌کردن Crosshair',
                  visualDensity: VisualDensity.compact, onPressed: () => setState(() {
                    _crosshairEnabled = !_crosshairEnabled; if (!_crosshairEnabled) _crosshair = null;
                  }), icon: const Icon(Icons.my_location, size: 17)),
                IconButton(tooltip: 'بازنشانی بزرگ‌نمایی و محور قیمت',
                  visualDensity: VisualDensity.compact, onPressed: _resetView,
                  icon: const Icon(Icons.fit_screen, size: 17)),
              ]),
            ),
            if (_activeTool == LBankDrawingType.fibonacciChannel)
              const Padding(
                padding: EdgeInsets.only(top: 3, bottom: 3),
                child: Text(
                  'کانال فیبوناچی: لمس اول و دوم برای خط روند، لمس سوم برای تعیین فاصله کانال',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                ),
              ),
            if (_activeTool == LBankDrawingType.text)
              const Padding(
                padding: EdgeInsets.only(top: 3, bottom: 3),
                child: Text(
                  'برای درج نوشته، یک‌بار روی نمودار لمس کن؛ برای ویرایش متن، سه‌بار سریع دکمه متن را لمس کن.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                ),
              ),
            if (_activeTool == LBankDrawingType.triangle)
              const Padding(
                padding: EdgeInsets.only(top: 3, bottom: 3),
                child: Text(
                  'برای رسم مثلث، سه نقطه را به‌ترتیب روی نمودار لمس کن.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                ),
              ),
            const SizedBox(height: 4),
            if (_error != null && _candles.isEmpty)
              SizedBox(
                height: 230,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off, size: 28),
                        const SizedBox(height: 8),
                        Text(
                          'دریافت نمودار از LBank ناموفق بود.\n$_error',
                          textAlign: TextAlign.center,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _load,
                          child: const Text('تلاش دوباره'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (_loading && _candles.isEmpty)
              const SizedBox(
                height: 230,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_candles.isEmpty)
              const SizedBox(
                height: 230,
                child: Center(
                  child: Text('هنوز کندلی برای این نماد دریافت نشده است.'),
                ),
              )
            else if (widget.expanded)
              Expanded(child: _buildChartSurface(theme))
            else
              SizedBox(height: 250, child: _buildChartSurface(theme)),
            if (_error != null && _candles.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'اتصال زنده قطع شده؛ تلاش برای اتصال مجدد ادامه دارد.',
                  style: TextStyle(
                    fontSize: 9,
                    color: theme.colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 3),
            Text(
              'منبع داده: API عمومی LBank  •  حرکت نمودار: کشیدن به چهار جهت؛ زوم زمانی: دو انگشت؛ زوم قیمت: کشیدن محور سمت راست.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LBankCandlePainter extends CustomPainter {
  _LBankCandlePainter({
    required this.candles,
    required this.visibleCount,
    required this.panOffset,
    required this.crosshair,
    required this.crosshairEnabled,
    required this.priceScale,
    required this.priceOffset,
    required this.rulerStart,
    required this.rulerEnd,
    required this.drawings,
    required this.selectedDrawingId,
    required this.draftStart,
    required this.draftEnd,
    required this.draftTrianglePoints,
    required this.draftChannelPoints,
    required this.activeTool,
    required this.fibRetracementLevels,
    required this.fibExtensionLevels,
    required this.textColor,
    required this.gridColor,
  });

  final List<LBankKline> candles;
  final int visibleCount;
  final int panOffset;
  final Offset? crosshair;
  final bool crosshairEnabled;
  final double priceScale;
  final double priceOffset;
  final Offset? rulerStart;
  final Offset? rulerEnd;
  final List<LBankChartDrawing> drawings;
  final String? selectedDrawingId;
  final Offset? draftStart;
  final Offset? draftEnd;
  final List<Offset> draftTrianglePoints;
  final List<Offset> draftChannelPoints;
  final LBankDrawingType? activeTool;
  final List<double> fibRetracementLevels;
  final List<double> fibExtensionLevels;
  final Color textColor;
  final Color gridColor;

  static const Color _up = Color(0xFF16A36A);
  static const Color _down = Color(0xFFE05260);

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.width <= 0 || size.height <= 0) return;

    const rightAxis = 66.0;
    const leftPad = 5.0;
    const topPad = 8.0;
    const bottomPad = 20.0;
    final plotWidth = size.width - rightAxis - leftPad;
    final plotHeight = size.height - topPad - bottomPad;
    final candleHeight = plotHeight * 0.77;
    final volumeTop = topPad + candleHeight + 10;
    final volumeHeight = plotHeight - candleHeight - 14;

    final maxPanOffset = math.max(0, candles.length - visibleCount).toInt();
    final end = panOffset < 0 ? candles.length :
        math.max(0, candles.length - math.min(panOffset, maxPanOffset)).toInt();
    final start = math.max(0, end - visibleCount).toInt();
    final visible = candles.sublist(start, end);
    final leadingEmptySlots = math.max(0, panOffset - maxPanOffset).toInt();
    final trailingEmptySlots = math.max(0, -panOffset).toInt();
    if (visible.isEmpty) return;

    var minPrice = visible.map((c) => c.low).reduce(math.min);
    var maxPrice = visible.map((c) => c.high).reduce(math.max);
    if (maxPrice <= minPrice) {
      final delta = math.max(0.00000001, maxPrice.abs() * 0.002);
      minPrice -= delta;
      maxPrice += delta;
    }
    final padding = (maxPrice - minPrice) * 0.08;
    minPrice -= padding;
    maxPrice += padding;
    final priceCenter = (maxPrice + minPrice) / 2;
    final scaledHalfRange = (maxPrice - minPrice) / (2 * priceScale);
    minPrice = priceCenter - scaledHalfRange + priceOffset;
    maxPrice = priceCenter + scaledHalfRange + priceOffset;
    final priceRange = maxPrice - minPrice;
    final maxVolume = visible.map((c) => c.volume).reduce(math.max);
    // Keep twenty candle slots empty on the right so drawings can extend
    // beyond the latest market candle without compressing the price history.
    final slot = plotWidth / (visibleCount + 20 + leadingEmptySlots + trailingEmptySlots);
    final bodyWidth = math.max(1.2, math.min(8.0, slot * 0.68));

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.7;
    final textStyle = TextStyle(color: textColor, fontSize: 9);
    final labelWidth = rightAxis - 5;

    double yFor(double price) =>
        topPad + (maxPrice - price) / priceRange * candleHeight;

    for (var i = 0; i <= 4; i++) {
      final y = topPad + candleHeight * i / 4;
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + plotWidth, y), gridPaint);
      final price = maxPrice - priceRange * i / 4;
      _drawText(
        canvas,
        _formatPrice(price),
        Offset(leftPad + plotWidth + 5, y - 6),
        textStyle,
        maxWidth: labelWidth,
      );
    }

    canvas.drawLine(
      Offset(leftPad, volumeTop),
      Offset(leftPad + plotWidth, volumeTop),
      gridPaint,
    );

    for (var i = 0; i < visible.length; i++) {
      final candle = visible[i];
      final x = leftPad + slot * (i + leadingEmptySlots - trailingEmptySlots + 0.5);
      final rising = candle.close >= candle.open;
      final color = rising ? _up : _down;
      final paint = Paint()
        ..color = color
        ..strokeWidth = math.max(1, bodyWidth * 0.22)
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
        Offset(x, yFor(candle.high)),
        Offset(x, yFor(candle.low)),
        paint,
      );

      final openY = yFor(candle.open);
      final closeY = yFor(candle.close);
      final bodyTop = math.min(openY, closeY);
      final bodyBottom = math.max(openY, closeY);
      final bodyRect = Rect.fromLTRB(
        x - bodyWidth / 2,
        bodyTop,
        x + bodyWidth / 2,
        math.max(bodyTop + 1.2, bodyBottom),
      );
      canvas.drawRect(
        bodyRect,
        Paint()..color = color,
      );

      final volumeBarHeight = maxVolume <= 0
          ? 0.0
          : candle.volume / maxVolume * math.max(1.0, volumeHeight);
      canvas.drawRect(
        Rect.fromLTRB(
          x - bodyWidth / 2,
          volumeTop + volumeHeight - volumeBarHeight,
          x + bodyWidth / 2,
          volumeTop + volumeHeight,
        ),
        Paint()..color = color.withValues(alpha: 0.55),
      );
    }

    final firstTime = visible.first.time;
    final lastTime = visible.last.time;
    _drawText(
      canvas,
      _formatTime(firstTime),
      Offset(leftPad, size.height - bottomPad + 4),
      textStyle,
      maxWidth: plotWidth / 2,
    );
    _drawText(
      canvas,
      _formatTime(lastTime),
      Offset(leftPad + plotWidth / 2, size.height - bottomPad + 4),
      textStyle,
      maxWidth: plotWidth / 2,
    );

    if (crosshairEnabled && crosshair != null &&
        crosshair!.dx >= leftPad &&
        crosshair!.dx <= leftPad + plotWidth &&
        crosshair!.dy >= topPad &&
        crosshair!.dy <= topPad + candleHeight) {
      final crossPaint = Paint()
        ..color = textColor.withValues(alpha: 0.65)
        ..strokeWidth = 0.7;
      canvas.drawLine(
        Offset(crosshair!.dx, topPad),
        Offset(crosshair!.dx, volumeTop + volumeHeight),
        crossPaint,
      );
      canvas.drawLine(
        Offset(leftPad, crosshair!.dy),
        Offset(leftPad + plotWidth, crosshair!.dy),
        crossPaint,
      );
      final index = ((crosshair!.dx - leftPad) / slot)
          .floor()
          .clamp(0, visible.length - 1)
          .toInt();
      final selected = visible[index];
      _drawText(
        canvas,
        _formatPrice(maxPrice -
            (crosshair!.dy - topPad) / candleHeight * priceRange),
        Offset(leftPad + plotWidth + 5, crosshair!.dy - 6),
        textStyle.copyWith(fontWeight: FontWeight.bold),
        maxWidth: labelWidth,
      );
      final info = 'O ${_formatPrice(selected.open)}  H ${_formatPrice(selected.high)}  L ${_formatPrice(selected.low)}  C ${_formatPrice(selected.close)}';
      _drawText(
        canvas,
        _formatTime(selected.time),
        Offset(math.max(leftPad, math.min(leftPad + plotWidth - 105, crosshair!.dx - 52)), size.height - bottomPad + 4),
        textStyle.copyWith(fontWeight: FontWeight.bold),
        maxWidth: 105,
      );
      _drawText(
        canvas,
        info,
        const Offset(4, 0),
        textStyle.copyWith(fontSize: 8, fontWeight: FontWeight.w600),
        maxWidth: plotWidth,
      );
    }

    for (final drawing in drawings) {
      if (drawing.anchors.isEmpty ||
          (drawing.anchors.length < 2 && drawing.type != LBankDrawingType.text)) continue;
      Offset screen(LBankChartPoint point) {
        final index = visible.indexWhere((c) => c.time.millisecondsSinceEpoch >= point.timeMs);
        final candleIndex = index < 0
            ? visible.length - 1 + ((point.timeMs - visible.last.time.millisecondsSinceEpoch) /
                (visible.length > 1 ? visible.last.time.difference(visible[visible.length - 2].time).inMilliseconds : 60000)).round()
            : index;
        final x = leftPad + slot * (candleIndex + leadingEmptySlots - trailingEmptySlots + 0.5);
        return Offset(x, yFor(point.price));
      }
      final a = screen(drawing.anchors.first);
      final b = screen(drawing.anchors.length > 1
          ? drawing.anchors[1]
          : drawing.anchors.first);
      final extra = drawing.anchors.length > 2
          ? screen(drawing.anchors[2])
          : null;
      final rawColor = Color(drawing.style.colorValue);
      final isRange = drawing.type == LBankDrawingType.datePriceRange;
      final rangeDirection = drawing.anchors.length >= 2
          ? drawing.anchors[1].price - drawing.anchors[0].price
          : 0.0;
      final color = isRange && drawing.style.autoDirectionColor
          ? (rangeDirection >= 0 ? const Color(0xFF16A36A) : const Color(0xFFE05260))
          : rawColor;
      final isPosition = drawing.type == LBankDrawingType.longPosition ||
          drawing.type == LBankDrawingType.shortPosition;
      final hasPositionLevels = isPosition && drawing.anchors.length >= 3;
      final riskPercent = hasPositionLevels && drawing.anchors.first.price != 0
          ? (drawing.anchors[1].price - drawing.anchors.first.price).abs() /
              drawing.anchors.first.price.abs() * 100
          : null;
      final rewardPercent = hasPositionLevels && drawing.anchors.first.price != 0
          ? (drawing.anchors[2].price - drawing.anchors.first.price).abs() /
              drawing.anchors.first.price.abs() * 100
          : null;
      _paintDrawing(
        canvas,
        size,
        drawing.type,
        a,
        b,
        thirdAnchor: extra,
        channelLevels: drawing.fibonacciLevels,
        extendChannelLeft: drawing.style.extendLeft,
        extendChannelRight: drawing.style.extendRight,
        positionRiskPercent: riskPercent,
        positionRewardPercent: rewardPercent,
        color: color,
        strokeWidth: drawing.style.strokeWidth,
        levels: drawing.fibonacciLevels,
        useLevelSnapshot: drawing.fibonacciProfileSlot != null,
        showLabels: drawing.style.showLabels,
        textValue: drawing.text,
        priceChangePercent: isRange && drawing.anchors.first.price != 0
            ? rangeDirection / drawing.anchors.first.price * 100
            : null,
      );
      if (drawing.id == selectedDrawingId) {
        final handle = Paint()..color = textColor..style = PaintingStyle.fill;
        canvas.drawCircle(a, 5, handle);
        canvas.drawCircle(b, 5, handle);
        if (extra != null) canvas.drawCircle(extra, 5, handle);
      }
    }
    if (draftStart != null && draftEnd != null && activeTool != null) {
      final draftColor = activeTool == LBankDrawingType.datePriceRange
          ? (draftEnd!.dy <= draftStart!.dy
              ? const Color(0xFF16A36A)
              : const Color(0xFFE05260))
          : const Color(0xFFFFB74D);
      _paintDrawing(
        canvas,
        size,
        activeTool!,
        draftStart!,
        draftEnd!,
        color: draftColor,
        priceChangePercent: activeTool == LBankDrawingType.datePriceRange
            ? ((maxPrice - (draftStart!.dy - topPad) / candleHeight * priceRange) == 0
                ? 0.0
                : ((maxPrice - (draftEnd!.dy - topPad) / candleHeight * priceRange) -
                    (maxPrice - (draftStart!.dy - topPad) / candleHeight * priceRange)) /
                    (maxPrice - (draftStart!.dy - topPad) / candleHeight * priceRange) * 100)
            : null,
      );
    }

    if (activeTool == LBankDrawingType.fibonacciChannel && draftChannelPoints.isNotEmpty) {
      final guide = Paint()
        ..color = const Color(0xFFFFB74D)
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;
      for (final point in draftChannelPoints) {
        canvas.drawCircle(point, 4, guide);
      }
      if (draftChannelPoints.length >= 2) {
        canvas.drawLine(draftChannelPoints[0], draftChannelPoints[1], guide);
      }
      if (draftChannelPoints.length >= 2 && draftChannelPoints.length < 3) {
        canvas.drawLine(draftChannelPoints[0], draftChannelPoints[1], guide);
      }
    }

    if (activeTool == LBankDrawingType.triangle && draftTrianglePoints.isNotEmpty) {
      final previewPaint = Paint()
        ..color = const Color(0xFFFFB74D)
        ..strokeWidth = 1.8
        ..style = PaintingStyle.stroke;
      for (final point in draftTrianglePoints) {
        canvas.drawCircle(point, 4, previewPaint);
      }
      if (draftTrianglePoints.length >= 2) {
        canvas.drawLine(draftTrianglePoints[0], draftTrianglePoints[1], previewPaint);
      }
    }

    if (rulerStart != null && rulerEnd != null) {
      _paintRuler(
        canvas,
        size,
        rulerStart!,
        rulerEnd!,
        visible,
        leftPad,
        plotWidth,
        topPad,
        candleHeight,
        minPrice,
        maxPrice,
        textStyle,
      );
    }
  }

  void _paintRuler(
    Canvas canvas,
    Size size,
    Offset startPoint,
    Offset endPoint,
    List<LBankKline> visible,
    double leftPad,
    double plotWidth,
    double topPad,
    double candleHeight,
    double minPrice,
    double maxPrice,
    TextStyle textStyle,
  ) {
    final plotRight = leftPad + plotWidth;
    final plotBottom = topPad + candleHeight;
    if (startPoint.dx < leftPad || startPoint.dx > plotRight ||
        endPoint.dx < leftPad || endPoint.dx > plotRight ||
        startPoint.dy < topPad || startPoint.dy > plotBottom ||
        endPoint.dy < topPad || endPoint.dy > plotBottom) {
      return;
    }

    final priceRange = maxPrice - minPrice;
    double priceAt(Offset point) =>
        maxPrice - (point.dy - topPad) / candleHeight * priceRange;
    final startPrice = priceAt(startPoint);
    final endPrice = priceAt(endPoint);
    final delta = endPrice - startPrice;
    final percent = startPrice == 0 ? 0.0 : delta / startPrice * 100;
    final slot = plotWidth / (visible.length + 20);
    int candleIndex(Offset point) => ((point.dx - leftPad) / slot)
        .floor()
        .clamp(0, visible.length - 1)
        .toInt();
    final startIndex = candleIndex(startPoint);
    final endIndex = candleIndex(endPoint);
    final candleCount = (endIndex - startIndex).abs();
    final rawDuration = visible[startIndex].time.difference(visible[endIndex].time);
    final duration = rawDuration.isNegative ? -rawDuration : rawDuration;

    final linePaint = Paint()
      ..color = const Color(0xFFFFB74D)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    canvas.drawLine(startPoint, endPoint, linePaint);
    final markerPaint = Paint()..color = const Color(0xFFFFB74D);
    canvas.drawCircle(startPoint, 4, markerPaint);
    canvas.drawCircle(endPoint, 4, markerPaint);

    String durationText;
    if (duration.inDays > 0) {
      durationText = '${duration.inDays}d ${duration.inHours.remainder(24)}h';
    } else if (duration.inHours > 0) {
      durationText = '${duration.inHours}h ${duration.inMinutes.remainder(60)}m';
    } else if (duration.inMinutes > 0) {
      durationText = '${duration.inMinutes}m';
    } else {
      durationText = '${duration.inSeconds}s';
    }
    final deltaText = '${delta >= 0 ? '+' : ''}${_formatPrice(delta)}';
    final info = '$deltaText  (${percent >= 0 ? '+' : ''}${percent.toStringAsFixed(2)}%)  •  $candleCount کندل  •  $durationText';
    final infoY = (math.min(startPoint.dy, endPoint.dy) - 19)
        .clamp(topPad, plotBottom - 16)
        .toDouble();
    final bg = Paint()..color = const Color(0xEE20242B);
    final textPainter = TextPainter(
      text: TextSpan(
        text: info,
        style: textStyle.copyWith(
          color: Colors.white,
          fontSize: 8,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(1, plotWidth - 8));
    final infoX = (math.min(startPoint.dx, endPoint.dx))
        .clamp(leftPad + 2, math.max(leftPad + 2, plotRight - textPainter.width - 8))
        .toDouble();
    final rect = Rect.fromLTWH(
      infoX - 3,
      infoY - 1,
      textPainter.width + 6,
      textPainter.height + 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(3)),
      bg,
    );
    textPainter.paint(canvas, Offset(infoX, infoY));
  }

  void _paintDrawing(
    Canvas canvas,
    Size size,
    LBankDrawingType type,
    Offset a,
    Offset b, {
    Offset? thirdAnchor,
    List<double> channelLevels = const [],
    bool extendChannelLeft = false,
    bool extendChannelRight = false,
    double? positionRiskPercent,
    double? positionRewardPercent,
    Color color = const Color(0xFFFFB74D),
    double strokeWidth = 1.8,
    List<double> levels = const [],
    bool useLevelSnapshot = false,
    bool showLabels = true,
    String textValue = '',
    double? priceChangePercent,
  }) {
    final paint = Paint()..color = color..strokeWidth = strokeWidth..style = PaintingStyle.stroke;
    switch (type) {
      case LBankDrawingType.horizontalLine:
        canvas.drawLine(Offset(4, a.dy), Offset(size.width - 68, a.dy), paint);
        break;
      case LBankDrawingType.triangle:
        if (thirdAnchor == null) {
          canvas.drawLine(a, b, paint);
        } else {
          final path = Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy)
            ..lineTo(thirdAnchor.dx, thirdAnchor.dy)
            ..close();
          canvas.drawPath(path, paint);
        }
        break;
      case LBankDrawingType.longPosition:
      case LBankDrawingType.shortPosition:
        if (thirdAnchor == null) {
          canvas.drawRect(Rect.fromPoints(a, b), paint);
          break;
        }
        final isLong = type == LBankDrawingType.longPosition;
        final entry = a;
        final stop = b;
        final target = thirdAnchor;
        final plotRight = size.width - 68;
        final left = math.max(5.0, entry.dx);
        final right = math.max(left + 24, math.min(plotRight, entry.dx + 110));
        final riskTop = math.min(entry.dy, stop.dy);
        final riskBottom = math.max(entry.dy, stop.dy);
        final rewardTop = math.min(entry.dy, target.dy);
        final rewardBottom = math.max(entry.dy, target.dy);
        final profitFill = Paint()
          ..color = const Color(0xFF16A36A).withValues(alpha: 0.20)
          ..style = PaintingStyle.fill;
        final lossFill = Paint()
          ..color = const Color(0xFFE05260).withValues(alpha: 0.20)
          ..style = PaintingStyle.fill;
        final borderPaint = Paint()
          ..color = color
          ..strokeWidth = strokeWidth
          ..style = PaintingStyle.stroke;
        canvas.drawRect(
          Rect.fromLTRB(left, rewardTop, right, math.max(rewardTop + 1, rewardBottom)),
          profitFill,
        );
        canvas.drawRect(
          Rect.fromLTRB(left, riskTop, right, math.max(riskTop + 1, riskBottom)),
          lossFill,
        );
        canvas.drawLine(Offset(left, entry.dy), Offset(right, entry.dy), borderPaint);
        canvas.drawLine(Offset(left, stop.dy), Offset(right, stop.dy), borderPaint);
        canvas.drawLine(Offset(left, target.dy), Offset(right, target.dy), borderPaint);
        canvas.drawLine(
          Offset(left, math.min(stop.dy, target.dy)),
          Offset(left, math.max(stop.dy, target.dy)),
          borderPaint,
        );
        final riskPct = positionRiskPercent ?? 0.5;
        final rewardPct = positionRewardPercent ?? 1.0;
        final rr = riskPct <= 0 ? 0.0 : rewardPct / riskPct;
        _drawText(
          canvas,
          isLong ? 'LONG' : 'SHORT',
          Offset(left + 3, math.max(2, math.min(entry.dy, target.dy) - 25)),
          const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
          maxWidth: math.max(1, right - left - 6),
        );
        _drawText(
          canvas,
          'TP +${rewardPct.toStringAsFixed(2)}%',
          Offset(left + 3, (rewardTop + rewardBottom) / 2 - 5),
          const TextStyle(color: Color(0xFF8FE0B5), fontSize: 8, fontWeight: FontWeight.w600),
          maxWidth: math.max(1, right - left - 6),
        );
        _drawText(
          canvas,
          'SL -${riskPct.toStringAsFixed(2)}%',
          Offset(left + 3, (riskTop + riskBottom) / 2 - 5),
          const TextStyle(color: Color(0xFFFFA0A8), fontSize: 8, fontWeight: FontWeight.w600),
          maxWidth: math.max(1, right - left - 6),
        );
        _drawText(
          canvas,
          'R/R 1:${rr.toStringAsFixed(2)}',
          Offset(left + 3, math.min(size.height - 12, math.max(2, math.max(riskBottom, rewardBottom) + 3))),
          const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w600),
          maxWidth: math.max(1, right - left - 6),
        );
        break;
      case LBankDrawingType.datePriceRange:
        final rect = Rect.fromPoints(a, b);
        final fill = Paint()
          ..color = color.withValues(alpha: 0.16)
          ..style = PaintingStyle.fill;
        canvas.drawRect(rect, fill);
        canvas.drawRect(rect, paint);
        final percent = priceChangePercent ?? 0.0;
        final label = '${percent >= 0 ? '+' : ''}${percent.toStringAsFixed(2)}%';
        final labelPainter = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: math.max(1, rect.width - 8));
        final labelX = (rect.center.dx - labelPainter.width / 2)
            .clamp(rect.left + 3, math.max(rect.left + 3, rect.right - labelPainter.width - 3))
            .toDouble();
        final labelY = (rect.center.dy - labelPainter.height / 2)
            .clamp(rect.top + 2, math.max(rect.top + 2, rect.bottom - labelPainter.height - 2))
            .toDouble();
        labelPainter.paint(canvas, Offset(labelX, labelY));
        break;
      case LBankDrawingType.fibonacciChannel:
        if (thirdAnchor == null) break;
        final dx = b.dx - a.dx;
        final dy = b.dy - a.dy;
        final length = math.sqrt(dx * dx + dy * dy);
        if (length <= 0.001) break;
        final normal = Offset(-dy / length, dx / length);
        final signedDistance = (thirdAnchor.dx - a.dx) * normal.dx +
            (thirdAnchor.dy - a.dy) * normal.dy;
        if (signedDistance.abs() <= 0.5) break;
        final levels = channelLevels.isEmpty
            ? const [0.0, 0.236, 0.382, 0.5, 0.618, 0.786, 1.0]
            : channelLevels;
        final extension = length * 4;
        final start = a - Offset(dx / length, dy / length) *
            (extendChannelLeft ? extension : 0);
        final end = b + Offset(dx / length, dy / length) *
            (extendChannelRight ? extension : 0);
        for (final level in levels) {
          final offset = normal * (signedDistance * level);
          final linePaint = Paint()
            ..color = color
            ..strokeWidth = strokeWidth
            ..style = PaintingStyle.stroke;
          canvas.drawLine(start + offset, end + offset, linePaint);
          if (showLabels) {
            _drawText(
              canvas,
              level.toString(),
              end + offset + const Offset(4, -5),
              TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.w600),
              maxWidth: math.max(1, size.width - end.dx - 72),
            );
          }
        }
        break;
      case LBankDrawingType.fibonacciRetracement:
      case LBankDrawingType.fibonacciTrendExtension:
        canvas.drawLine(a, b, paint);
        final top = math.min(a.dy, b.dy), bottom = math.max(a.dy, b.dy);
        final activeLevels = useLevelSnapshot
            ? levels
            : (type == LBankDrawingType.fibonacciRetracement
                ? fibRetracementLevels
                : fibExtensionLevels);
        for (final level in activeLevels) {
          final y = top + (bottom - top) * level;
          final levelPaint = Paint()
            ..color = color.withValues(alpha: 0.8)
            ..strokeWidth = strokeWidth;
          canvas.drawLine(
            Offset(math.min(a.dx, b.dx), y),
            Offset(math.max(a.dx, b.dx), y),
            levelPaint,
          );
          if (showLabels) {
            _drawText(
              canvas,
              level.toString(),
              Offset(math.max(a.dx, b.dx) + 3, y - 5),
              TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.w600),
              maxWidth: math.max(1, size.width - math.max(a.dx, b.dx) - 70),
            );
          }
        }
        break;
      case LBankDrawingType.trendLine:
        canvas.drawLine(a, b, paint);
        break;
      case LBankDrawingType.text:
        final label = textValue.trim().isEmpty ? 'متن' : textValue;
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.right,
          maxLines: 5,
        )..layout(maxWidth: math.max(80, size.width * 0.55));
        final background = Paint()
          ..color = const Color(0xAA20242B)
          ..style = PaintingStyle.fill;
        final rect = Rect.fromLTWH(
          a.dx - 4,
          a.dy - 3,
          tp.width + 8,
          tp.height + 6,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          background,
        );
        tp.paint(canvas, Offset(a.dx, a.dy));
        break;
    }
  }

  String _formatPrice(double value) {
    if (value.abs() >= 1000) return value.toStringAsFixed(2);
    if (value.abs() >= 1) return value.toStringAsFixed(4);
    return value.toStringAsPrecision(5);
  }

  String _formatTime(DateTime time) {
    final local = time.toLocal();
    return '${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  void _drawText(
    Canvas canvas,
    String value,
    Offset offset,
    TextStyle style, {
    required double maxWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(1.0, maxWidth));
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _LBankCandlePainter oldDelegate) => true;
}

