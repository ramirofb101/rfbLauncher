import 'package:flutter/material.dart';

/// Asks for a line of text with an on-screen keyboard that is driven entirely
/// by the D-pad. Returns the trimmed text, or null when the dialog is
/// dismissed (BACK on the remote).
///
/// Flutter's stock [TextField] cannot be used with a TV remote on Chromecast /
/// Google TV: Flutter keeps the key events, so the arrow keys never reach the
/// system keyboard and OK acts as Enter (flutter/flutter#154924). This dialog
/// does not use the system keyboard at all.
Future<String?> showTvKeyboardDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialValue = '',
  String? hint,
  int maxLength = 40,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => TvKeyboardDialog(
      title: title,
      confirmLabel: confirmLabel,
      initialValue: initialValue,
      hint: hint,
      maxLength: maxLength,
    ),
  );
}

class TvKeyboardDialog extends StatefulWidget {
  final String title;
  final String confirmLabel;
  final String initialValue;
  final String? hint;
  final int maxLength;

  const TvKeyboardDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    this.initialValue = '',
    this.hint,
    this.maxLength = 40,
  });

  /// Letters are typed in lower case. Accents are left out on purpose: city
  /// and wallpaper searches ignore them ("cordoba" finds Córdoba).
  static const List<String> rows = [
    '1234567890',
    'qwertyuiop',
    'asdfghjklñ',
    "zxcvbnm-'.",
  ];

  @override
  State<TvKeyboardDialog> createState() => _TvKeyboardDialogState();
}

class _TvKeyboardDialogState extends State<TvKeyboardDialog> {
  late String _text;

  @override
  void initState() {
    super.initState();
    _text = widget.initialValue;
  }

  void _type(String character) {
    if (_text.length >= widget.maxLength) return;
    setState(() => _text += character);
  }

  void _backspace() {
    if (_text.isEmpty) return;
    setState(() => _text = _text.substring(0, _text.length - 1));
  }

  void _clear() {
    if (_text.isEmpty) return;
    setState(() => _text = '');
  }

  void _confirm() {
    final value = _text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 12),
              _TextDisplay(text: _text, hint: widget.hint),
              const SizedBox(height: 12),
              for (var r = 0; r < TvKeyboardDialog.rows.length; r++)
                _KeyRow(
                  children: [
                    for (var c = 0; c < TvKeyboardDialog.rows[r].length; c++)
                      _KeyButton(
                        // The first letter is the natural place to start.
                        autofocus: r == 1 && c == 0,
                        onPressed: () => _type(TvKeyboardDialog.rows[r][c]),
                        child: Text(TvKeyboardDialog.rows[r][c].toUpperCase()),
                      ),
                  ],
                ),
              _KeyRow(
                children: [
                  _KeyButton(
                    flex: 3,
                    onPressed: () => _type(' '),
                    child: const Icon(Icons.space_bar),
                  ),
                  _KeyButton(
                    flex: 2,
                    onPressed: _backspace,
                    child: const Icon(Icons.backspace_outlined),
                  ),
                  _KeyButton(
                    flex: 2,
                    onPressed: _clear,
                    child: const Icon(Icons.clear_all),
                  ),
                  _KeyButton(
                    flex: 3,
                    highlighted: true,
                    onPressed: _confirm,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.search, size: 20),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(widget.confirmLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextDisplay extends StatelessWidget {
  final String text;
  final String? hint;

  const _TextDisplay({required this.text, this.hint});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w500);
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Flexible(
            child: Text(
              text.isEmpty ? (hint ?? '') : text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.isEmpty ? style?.copyWith(color: Colors.white38) : style,
            ),
          ),
          Container(width: 2, height: 26, margin: const EdgeInsets.only(left: 2), color: Colors.white70),
        ],
      ),
    );
  }
}

class _KeyRow extends StatelessWidget {
  final List<_KeyButton> children;

  const _KeyRow({required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          for (final key in children)
            Expanded(
              flex: key.flex,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: key),
            ),
        ],
      ),
    );
  }
}

class _KeyButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onPressed;
  final bool autofocus;
  final bool highlighted;
  final int flex;

  const _KeyButton({
    required this.child,
    required this.onPressed,
    this.autofocus = false,
    this.highlighted = false,
    this.flex = 1,
  });

  @override
  State<_KeyButton> createState() => _KeyButtonState();
}

class _KeyButtonState extends State<_KeyButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final Color background = _focused
        ? accent
        : widget.highlighted
            ? accent.withValues(alpha: 0.35)
            : Colors.white.withValues(alpha: 0.08);

    // FocusableActionDetector reacts to the remote's OK / Enter (ActivateIntent)
    // and reports real focus, so the highlight shows from the first frame.
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onFocusChange: (focused) => setState(() => _focused = focused),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          widget.onPressed();
          return null;
        }),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _focused ? Colors.white : Colors.transparent, width: 2),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white),
            child: IconTheme.merge(
              data: const IconThemeData(color: Colors.white, size: 22),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
