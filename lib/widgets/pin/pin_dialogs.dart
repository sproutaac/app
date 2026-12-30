// pin_dialogs.dart — the Edit Mode PIN boxes and dialogs, shared by setup,
// the home screen and Edit Mode. Each profile has its own PIN (#52).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/pin_store.dart';

/// PIN boxes take digits only, typed or pasted (#42).
final pinFormatters = [FilteringTextInputFormatter.digitsOnly];

/// Why [pin] and [confirm] can't be saved, or null if they can.
String? pinProblem(String pin, String confirm) {
  if (!RegExp(r'^\d{4}$').hasMatch(pin.trim())) {
    return 'PIN must be exactly 4 digits';
  }
  if (pin.trim() != confirm.trim()) return "PINs don't match";
  return null;
}

/// PIN and Confirm PIN boxes
class PinFields extends StatelessWidget {
  const PinFields({
    super.key,
    required this.pin,
    required this.confirm,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.pinLabel = 'PIN',
    this.confirmLabel = 'Confirm PIN',
  });

  final TextEditingController pin;
  final TextEditingController confirm;
  final String? error;
  final VoidCallback? onChanged;
  final VoidCallback? onSubmitted;
  final bool autofocus;
  final String pinLabel;
  final String confirmLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const Key('pin-field'),
          controller: pin,
          keyboardType: TextInputType.number,
          inputFormatters: pinFormatters,
          maxLength: 4,
          obscureText: true,
          autofocus: autofocus,
          decoration: InputDecoration(labelText: pinLabel, counterText: ''),
          onChanged: (_) => onChanged?.call(),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('pin-confirm-field'),
          controller: confirm,
          keyboardType: TextInputType.number,
          inputFormatters: pinFormatters,
          maxLength: 4,
          obscureText: true,
          decoration: InputDecoration(labelText: confirmLabel, counterText: ''),
          onChanged: (_) => onChanged?.call(),
          onSubmitted: (_) => onSubmitted?.call(),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
        ],
      ],
    );
  }
}

/// Choose a PIN (enter and confirm). Returns the PIN, or null if cancelled.
class SetPinDialog extends StatefulWidget {
  const SetPinDialog({
    super.key,
    this.title = 'Set Edit Mode PIN',
    this.message =
        "Choose a 4-digit PIN so children can't accidentally edit the board.",
    this.action = 'Set PIN',
    this.pinLabel = 'PIN',
    this.isCurrent,
  });

  final String title;
  final String message;
  final String action;
  final String pinLabel;

  /// Changing a PIN: true if this is the PIN already set, which is refused
  final Future<bool> Function(String pin)? isCurrent;

  @override
  State<SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends State<SetPinDialog> {
  final _pin1 = TextEditingController();
  final _pin2 = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin1.dispose();
    _pin2.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final problem = pinProblem(_pin1.text, _pin2.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final pin = _pin1.text.trim();
    if (widget.isCurrent != null && await widget.isCurrent!(pin)) {
      if (!mounted) return;
      _pin1.clear();
      _pin2.clear();
      setState(() => _error = 'That is already the PIN. Choose a new one.');
      return;
    }
    if (mounted) Navigator.pop(context, pin);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message,
                style: const TextStyle(fontSize: 14, color: Colors.black54)),
            const SizedBox(height: 20),
            PinFields(
              pin: _pin1,
              confirm: _pin2,
              error: _error,
              autofocus: true,
              pinLabel: widget.pinLabel,
              onChanged: () => setState(() => _error = null),
              onSubmitted: _submit,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}

/// Enter a PIN. Returns true once it's right, false if cancelled.
class VerifyPinDialog extends StatefulWidget {
  const VerifyPinDialog({
    super.key,
    required this.verify,
    this.allowLetters = false,
    this.title = 'Edit Mode PIN',
    this.message,
    this.action = 'Unlock',
  });

  final Future<bool> Function(String pin) verify;

  /// A PIN set in v0.1.x may have letters (#42); it still has to unlock
  final bool allowLetters;
  final String title;
  final String? message;
  final String action;

  @override
  State<VerifyPinDialog> createState() => _VerifyPinDialogState();
}

class _VerifyPinDialogState extends State<VerifyPinDialog> {
  final _controller = TextEditingController();
  bool _wrong = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await widget.verify(_controller.text.trim());
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      _controller.clear();
      setState(() => _wrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: _controller,
      keyboardType: widget.allowLetters
          ? TextInputType.visiblePassword
          : TextInputType.number,
      inputFormatters: widget.allowLetters ? null : pinFormatters,
      maxLength: 4,
      obscureText: true,
      autofocus: true,
      decoration: InputDecoration(
        labelText: 'Enter PIN',
        counterText: '',
        errorText: _wrong ? 'Incorrect PIN' : null,
      ),
      onChanged: (_) => setState(() => _wrong = false),
      onSubmitted: (_) => _submit(),
    );
    return AlertDialog(
      title: Text(widget.title),
      content: widget.message == null
          ? field
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.message!,
                    style:
                        const TextStyle(fontSize: 14, color: Colors.black54)),
                const SizedBox(height: 12),
                field,
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}

/// Asks for [profileId]'s PIN; if it has none yet, asks to set one first.
/// Returns true once the caregiver is through.
Future<bool> askForProfilePin(
  BuildContext context,
  PinStore pins,
  int profileId, {
  String title = 'Edit Mode PIN',
  String? message,
  String action = 'Unlock',
}) async {
  if (await pins.hasPin(profileId)) {
    final letters = await pins.savedPinHasLetters(profileId);
    if (!context.mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VerifyPinDialog(
        verify: (pin) => pins.verify(profileId, pin),
        allowLetters: letters,
        title: title,
        message: message,
        action: action,
      ),
    );
    return ok == true;
  }
  if (!context.mounted) return false;
  final pin = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const SetPinDialog(),
  );
  if (pin == null) return false;
  await pins.setPin(profileId, pin);
  return true;
}
