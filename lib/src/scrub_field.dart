import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrubfield/src/numeric_expression.dart';

/// Parses the display text of a [ScrubField].
typedef ScrubFieldParser = double? Function(String source);

/// A compact numeric field for dialogs and property panels.
///
/// By default the field reports a value only when the user commits it — on
/// Enter or focus loss — so half-typed numbers never reach a document. Dialogs
/// can additionally receive complete values during typing through [onChanged].
///
/// Up and Down step the value by [step] — ten times more with Shift, a tenth
/// with Alt — and the label of a property row around a single field adjusts it
/// when dragged. Rejected expressions and clamped values display an explanation
/// below the field.
class ScrubField extends StatefulWidget {
  /// Value shown in the field.
  final double value;

  /// Shows an indeterminate value until the user deliberately supplies one.
  final bool mixed;

  /// Called with the parsed value when editing is committed.
  final ValueChanged<double> onCommitted;

  /// Receives each complete numeric value while the user types.
  ///
  /// Leave this unset for document properties that should only create an edit
  /// on commit. Dialog previews set it so their Apply button always reads the
  /// value currently visible in the field.
  final ValueChanged<double>? onChanged;

  /// Reports whether the visible draft parses within this field's limits.
  ///
  /// Dialogs use this to prevent submitting an older value behind invalid text.
  /// Committing a rejected draft restores the saved value and reports true.
  final ValueChanged<bool>? onValidityChanged;

  /// Appended after the number, e.g. `°` or `px`.
  final String? suffix;

  /// Replaces the [suffix] text inside the field, such as a unit menu.
  final Widget? trailing;

  /// Visible label that can be dragged horizontally.
  final String label;

  /// Ratios from each accepted suffix to the current displayed unit.
  final Map<String, double> unitScales;

  /// Reference for a standalone percentage. By default 50% evaluates to 0.5.
  final double? percentageReference;

  /// Message shown when the expression cannot be evaluated.
  final String invalidMessage;

  /// Message shown when the result reaches a configured limit.
  final String rangeMessage;

  /// Inclusive lower bound.
  final double? min;

  /// Largest accepted value, or `null` for no bound.
  final double? max;

  /// Accessible name of the field.
  final String? semanticsLabel;

  /// Digits shown after the decimal point for non-integer values.
  final int decimalPlaces;

  /// Whether the field accepts focus and edits.
  final bool enabled;

  /// Increment applied by the arrow keys and by one pixel of label scrubbing.
  final double step;

  /// Optional parser used when the field needs unit-specific semantics.
  ///
  /// Ordinary fields use the shared arithmetic parser automatically.
  final ScrubFieldParser? parser;

  /// How long a rejected entry keeps the field highlighted.
  static const Duration invalidFlashDuration = Duration(seconds: 5);

  /// Creates a numeric field.
  const ScrubField({
    super.key,
    required this.label,
    this.unitScales = const {},
    this.percentageReference,
    this.invalidMessage = 'Invalid expression',
    this.rangeMessage = 'Value limited to range',
    required this.value,
    required this.onCommitted,
    this.onChanged,
    this.onValidityChanged,
    this.suffix,
    this.trailing,
    this.min,
    this.max,
    this.semanticsLabel,
    this.decimalPlaces = 2,
    this.enabled = true,
    this.parser,
    this.step = 1,
    this.mixed = false,
  }) : assert(step > 0 && step < double.infinity, 'Step must be finite and positive.'),
       assert(decimalPlaces >= 0 && decimalPlaces <= 15, 'Choose a precision between zero and fifteen places.'),
       assert(min == null || max == null || min <= max, 'Minimum exceeds maximum.'),
       assert(value > double.negativeInfinity && value < double.infinity, 'Expected a finite value.');

  @override
  State<ScrubField> createState() => _ScrubFieldState();
}

/// Keeps the draft text, live preview and drag state of a [ScrubField].
class _ScrubFieldState extends State<ScrubField> {
  /// Text being edited.
  late final TextEditingController _controller;

  /// Keeps the start and sign visible when a long committed value loses focus.
  final ScrollController _scrollController = ScrollController();

  /// Focus of the text input, used to commit on blur.
  late final FocusNode _focusNode;

  /// Original value used by Escape and standalone percentages.
  late double _baseline = widget.value;

  /// Whether the controller is being synchronized from widget state.
  bool _synchronizingText = false;

  /// Text last synchronized from the model or accepted on commit.
  late String _synchronizedText;

  /// Whether the user changed the text, rather than merely focusing it.
  bool _edited = false;

  /// Validity most recently reported to the surrounding form.
  bool _valid = true;

  /// Last live preview, distinguished from external changes such as Undo.
  double? _previewValue;

  /// Unrounded value accumulated by the label drag in progress.
  double? _scrubValue;

  /// Whether the last committed expression or range needs an explanation.
  bool _invalid = false;

  /// Whether the notice explains an adjusted range rather than bad syntax.
  bool _outOfRange = false;

  /// Language tag whose decimal separator the displayed value uses.
  String _locale = 'en';

  /// Clears [_invalid] once the rejection has been seen.
  Timer? _invalidTimer;

  @override
  void initState() {
    super.initState();
    _synchronizedText = widget.mixed ? '—' : _format(widget.value);
    _controller = TextEditingController(text: _synchronizedText);
    // The locale is only known once dependencies resolve; see
    // [didChangeDependencies], which rewrites the text with its separator.
    _focusNode = FocusNode(onKeyEvent: _onKeyEvent)..addListener(_onFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final String locale = Localizations.localeOf(context).toString();
    if (locale != _locale) {
      _locale = locale;
      if (!_edited) {
        _setText(widget.mixed ? '—' : _format(widget.value));
      }
    }
  }

  @override
  void didUpdateWidget(ScrubField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool valueChanged = widget.value != oldWidget.value || widget.mixed != oldWidget.mixed;
    final bool previewEcho = (_scrubValue != null || _focusNode.hasFocus) && widget.value == _previewValue;
    // Preserve incomplete typing through its own preview feedback, but never
    // let a stale focused value overwrite an external edit or an undo.
    if ((valueChanged && !previewEcho) || widget.decimalPlaces != oldWidget.decimalPlaces || widget.enabled != oldWidget.enabled) {
      _edited = false;
      _baseline = widget.value;
      _scrubValue = null;
      _previewValue = null;
      _setText(widget.mixed ? '—' : _format(widget.value));
    }
  }

  @override
  void dispose() {
    _invalidTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String name = widget.semanticsLabel ?? widget.label;
    return Row(
      children: [
        Flexible(
          child: MouseRegion(
            cursor: widget.enabled ? SystemMouseCursors.resizeLeftRight : SystemMouseCursors.basic,
            child: GestureDetector(
              behavior: .opaque,
              dragStartBehavior: .down,
              onTap: widget.enabled ? _focusNode.requestFocus : null,
              onHorizontalDragStart: widget.enabled ? (_) => _beginScrub() : null,
              onHorizontalDragUpdate: widget.enabled ? (event) => _scrubBy(event.delta.dx * _multiplier()) : null,
              onHorizontalDragEnd: widget.enabled ? (_) => _endScrub() : null,
              onHorizontalDragCancel: widget.enabled ? _cancelScrub : null,
              // An accepted Flutter drag ends even on a pointer cancellation.
              // Roll back before the recognizer dispatches its end callback.
              child: Listener(
                behavior: .opaque,
                onPointerCancel: (_) => _cancelScrub(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                  child: Text(widget.label, overflow: .ellipsis),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Semantics(
            label: name,
            child: TextField(
              enabled: widget.enabled,
              controller: _controller,
              focusNode: _focusNode,
              scrollController: _scrollController,
              textAlign: .end,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => _onTextChanged(_controller.value),
              onSubmitted: (_) => _commit(),
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                suffixText: widget.suffix,
                suffixIcon: widget.trailing,
                errorText: _invalid ? (_outOfRange ? widget.rangeMessage : widget.invalidMessage) : null,
                errorMaxLines: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Applies the desktop modifiers equally to typing and dragging.
  double _multiplier() => HardwareKeyboard.instance.isShiftPressed
      ? 10
      : HardwareKeyboard.instance.isAltPressed
      ? 0.1
      : 1;

  /// Dismisses feedback when the user starts another edit.
  void _clearFeedback() {
    _invalidTimer?.cancel();
    if (_invalid) {
      setState(() => _invalid = false);
    }
  }

  /// Starts a fresh drag at the last confirmed value.
  void _beginScrub() {
    _clearFeedback();
    // A half-typed entry is abandoned: the drag starts from the model value.
    _edited = false;
    _previewValue = null;
    _baseline = widget.value;
    _scrubValue = widget.value;
  }

  /// Accumulates fractional drag steps without intermediate rounding.
  void _scrubBy(double steps) {
    final double? start = _scrubValue;
    if (start == null) {
      return;
    }
    _scrubValue = start + steps * widget.step;
    final double value = _clamp(_rounded(_scrubValue!));
    if (_format(value) == _controller.text) {
      return;
    }
    _setText(_format(value));
    if (value != _previewValue) {
      _previewValue = value;
      widget.onChanged?.call(value);
    }
  }

  /// Restores the starting value on pointer cancellation without committing.
  void _cancelScrub() {
    if (_scrubValue == null) {
      return;
    }
    _scrubValue = null;
    final bool previewed = _previewValue != null;
    _previewValue = null;
    _setText(widget.mixed ? '—' : _format(_baseline));
    if (previewed) {
      widget.onChanged?.call(_baseline);
    }
  }

  /// Commits once even if the parent echoed every live preview.
  void _endScrub() {
    final bool previewed = _previewValue != null;
    final double? scrubbed = _scrubValue;
    _scrubValue = null;
    _previewValue = null;
    if (scrubbed == null || !mounted) {
      return;
    }
    final double value = _clamp(_rounded(scrubbed));
    _baseline = value;
    _setText(_format(value));
    if (widget.mixed || value != widget.value || previewed) {
      widget.onCommitted(value);
    }
  }

  /// Commits one step for each arrow key event.
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      // Leave Escape to an enclosing dialog when there is nothing to abandon.
      if (_scrubValue == null && !_edited && _previewValue == null && !_invalid) {
        return KeyEventResult.ignored;
      }
      if (_scrubValue != null) {
        _cancelScrub();
        return KeyEventResult.handled;
      }
      final double? preview = _previewValue;
      _edited = false;
      _previewValue = null;
      _clearFeedback();
      _setText(widget.mixed ? '—' : _format(_baseline));
      if (preview != null) {
        widget.onChanged?.call(_baseline);
      }
      return KeyEventResult.handled;
    }
    final double direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => 1,
      LogicalKeyboardKey.arrowDown => -1,
      _ => 0,
    };
    if (direction == 0 || !widget.enabled) {
      return KeyEventResult.ignored;
    }
    _clearFeedback();
    final double base = _parse(_controller.text) ?? widget.value;
    final double value = _clamp(_rounded(base + direction * widget.step * _multiplier()));
    _baseline = value;
    _edited = false;
    _previewValue = null;
    _setText(_format(value));
    _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
    if (widget.mixed || value != widget.value) {
      widget.onCommitted(value);
    }
    return KeyEventResult.handled;
  }

  /// Rounds [value] to the digits the field displays, so stepping never
  /// commits a value the user cannot see.
  double _rounded(double value) {
    final double scale = math.pow(10, widget.decimalPlaces).toDouble();
    return (value * scale).roundToDouble() / scale;
  }

  /// Highlights the field briefly after rejecting its text.
  void _flashInvalid({bool outOfRange = false}) {
    // Focus can leave while the tree is locked, e.g. when a dialog closes.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _flashInvalid(outOfRange: outOfRange);
        }
      });
      return;
    }
    _invalidTimer?.cancel();
    setState(() {
      _invalid = true;
      _outOfRange = outOfRange;
    });
    _invalidTimer = Timer(ScrubField.invalidFlashDuration, () {
      if (mounted) {
        setState(() => _invalid = false);
      }
    });
  }

  /// Commits the typed value when the field loses focus.
  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
      _baseline = widget.value;
    }
    if (!_focusNode.hasFocus && _scrubValue == null) {
      _commit();
      // EditableText may still scroll to the old caret during this frame.
      // Restore the leading digits after its layout and caret updates finish.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_focusNode.hasFocus && _scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.minScrollExtent);
        }
      });
    }
  }

  /// Reports a valid in-progress value without forcing incomplete text to parse.
  void _onTextChanged(TextEditingValue editingValue) {
    if (_synchronizingText) {
      return;
    }
    _clearFeedback();
    _edited = editingValue.text != _synchronizedText;
    final ValueChanged<double>? onChanged = widget.onChanged;
    final double? value = _parse(editingValue.text);
    _reportValidity(value != null && value == _clamp(value));
    // Returning to the original text must also undo a previous live preview.
    if ((_edited || _previewValue != null) && onChanged != null && value != null) {
      final double previewValue = _clamp(value);
      if (previewValue != _previewValue) {
        _previewValue = previewValue;
        onChanged(previewValue);
      }
    }
  }

  /// Parses the typed value and reports it through [ScrubField.onCommitted].
  void _commit() {
    // A preview may already have updated the model. Its final commit still
    // closes the caller's continuous edit after that preview echo.
    if (!_edited && _previewValue == null) {
      return;
    }
    final bool previewed = _previewValue != null;
    final bool edited = (_edited || previewed) && widget.enabled;
    final double? parsed = edited ? _parse(_controller.text) : null;
    _edited = false;
    _previewValue = null;
    if (parsed == null) {
      if (edited && mounted) {
        _flashInvalid();
      }
      if (edited && previewed) {
        widget.onChanged?.call(_baseline);
      }
      _setText(widget.mixed ? '—' : _format(edited ? _baseline : widget.value));
      return;
    }

    final double value = _clamp(parsed);
    _baseline = value;
    _setText(_format(value));
    if (value != parsed) {
      _flashInvalid(outOfRange: true);
    }
    if (widget.mixed || value != widget.value || previewed) {
      widget.onCommitted(value);
    }
  }

  /// Parses a finite arithmetic expression with caller-specific semantics.
  double? _parse(String text) {
    final ScrubFieldParser? parser = widget.parser;
    if (parser != null) {
      final double? value = parser(text);
      return value != null && value.isFinite ? value : null;
    }
    return tryEvaluateNumericExpression(
      text,
      unitScales: widget.unitScales,
      percentageReference: widget.percentageReference,
      standalonePercentagePoints: widget.suffix == '%',
    );
  }

  /// Restricts [value] to the optional limits of this field.
  double _clamp(double value) {
    double result = value;
    if (widget.min case final double min?) {
      result = result < min ? min : result;
    }
    if (widget.max case final double max?) {
      result = result > max ? max : result;
    }
    return result;
  }

  /// Updates form validity without rebuilding an ancestor during a build.
  void _reportValidity(bool valid) {
    if (_valid == valid) {
      return;
    }
    _valid = valid;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _valid == valid) {
          widget.onValidityChanged?.call(valid);
        }
      });
    } else {
      widget.onValidityChanged?.call(valid);
    }
  }

  /// Replaces controller text without reporting it as fresh keyboard input.
  void _setText(String text) {
    _reportValidity(true);
    _synchronizedText = text;
    _synchronizingText = true;
    try {
      _controller.text = text;
    } finally {
      _synchronizingText = false;
    }
  }

  /// Formats [value] for display in the interface language.
  ///
  /// Whole numbers are shown without a decimal point. A fraction takes the
  /// decimal separator of the interface language, which the parser accepts.
  String _format(double value) {
    final NumberFormat formatter = NumberFormat.decimalPattern(_locale)
      ..turnOffGrouping()
      ..maximumFractionDigits = widget.decimalPlaces;
    return formatter.format(value);
  }
}
