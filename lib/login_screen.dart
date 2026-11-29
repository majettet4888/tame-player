import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'state.dart';
import 'theme.dart';
import 'xtream.dart';

class LoginScreen extends StatefulWidget {
  final AppState app;
  final bool addMode;

  /// When set, edits that subscription's login instead of adding a new one.
  final int? editIndex;
  const LoginScreen({super.key, required this.app, this.addMode = false, this.editIndex});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  String? _err;

  bool get _editing => widget.editIndex != null;

  @override
  void initState() {
    super.initState();
    final i = widget.editIndex;
    if (i != null && i < widget.app.accounts.length) {
      final a = widget.app.accounts[i];
      _name.text = a.name;
      _server.text = a.server;
      _user.text = a.user;
      _pass.text = a.pass;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _server.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    var server = _server.text.trim();
    final user = _user.text.trim();
    final pass = _pass.text;
    if (server.isEmpty || user.isEmpty || pass.isEmpty) {
      setState(() => _err = 'Fill in the server, username and password.');
      return;
    }
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(server)) server = 'http://$server';
    while (server.endsWith('/')) {
      server = server.substring(0, server.length - 1);
    }
    final name = _name.text.trim().isEmpty ? 'Subscription ${widget.app.accounts.length + 1}' : _name.text.trim();
    setState(() {
      _busy = true;
      _err = null;
    });
    final acct = Account(name: name, server: server, user: user, pass: pass);
    final err = _editing ? await widget.app.updateAccount(widget.editIndex!, acct) : await widget.app.addAccount(acct);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _err = err;
      });
      return;
    }
    if (widget.addMode || _editing) Navigator.of(context).pop();
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: ts(16, c: const Color(0xFF8FA3B8)),
        filled: true,
        fillColor: const Color(0xFF20395A),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF3A5C85), width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: TP.orange, width: 2),
        ),
      );

  Widget _field(String label, TextEditingController c,
      {String hint = '', bool obscure = false, bool autofocus = false, TextInputAction action = TextInputAction.next, VoidCallback? onDone}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: ts(13, c: const Color(0xFFB8C8D8))),
        const SizedBox(height: 6),
        _RemoteField(
          controller: c,
          obscure: obscure,
          autofocus: autofocus,
          action: action,
          decoration: _dec(hint),
          onDone: onDone,
        ),
      ]),
    );
  }

  ButtonStyle _btn(Color bg, Color fg) => ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(bg),
        foregroundColor: WidgetStatePropertyAll(fg),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 16)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        side: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused) ? const BorderSide(color: Colors.white, width: 2) : BorderSide.none,
        ),
        textStyle: WidgetStatePropertyAll(ts(16, w: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    final form = Container(
      width: 420,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: const Color(0xD91D3758),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x24C9D2DC)),
      ),
      child: FocusTraversalGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(_editing ? 'Change login details' : (widget.addMode ? 'Add a subscription' : 'Sign in with Xtream Codes'),
              style: ts(20, w: FontWeight.w700)),
          if (_editing) ...[
            const SizedBox(height: 6),
            Text('Your favorites, hidden channels, locks and reminders stay as they are.',
                style: ts(13.5, c: const Color(0xFFB8C8D8), h: 1.35)),
          ],
          const SizedBox(height: 16),
          _field('Server URL', _server, hint: 'http://provider.com:8080', autofocus: true),
          _field('Username', _user),
          _field('Password', _pass, obscure: true, action: TextInputAction.next),
          _field('Name (optional)', _name, hint: 'e.g. Main 4-screen', action: TextInputAction.done, onDone: _submit),
          const SizedBox(height: 4),
          Row(children: [
            if (widget.addMode || _editing) ...[
              Expanded(
                child: FilledButton(
                  style: _btn(const Color(0xFF35577F), Colors.white),
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: FilledButton(
                style: _btn(TP.orange, const Color(0xFF111111)),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF111111)))
                    : Text(_editing ? 'Save' : (widget.addMode ? 'Add' : 'Sign in')),
              ),
            ),
          ]),
          if (_err != null) ...[
            const SizedBox(height: 12),
            Text(_err!, style: ts(14, c: const Color(0xFFF3B064), h: 1.4)),
          ],
          const SizedBox(height: 10),
          Text('Your login is saved only on this device.', style: ts(12.5, c: const Color(0xFF9FB2C7))),
        ]),
      ),
    );

    final brand = Column(mainAxisSize: MainAxisSize.min, children: [
      Image.asset('assets/logo.png', width: 170),
      const SizedBox(height: 8),
      const BrandName(size: 40),
      const SizedBox(height: 4),
      Text('Live TV · Full TV Guide · Xtream Codes', style: ts(15, c: TP.dim2)),
    ]);

    return Scaffold(
      backgroundColor: TP.bgBot,
      body: Container(
        decoration: TP.background,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 56,
                runSpacing: 28,
                children: [brand, form],
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// A text box that works with a TV remote:
/// arrows move between boxes, OK opens the keyboard, the keyboard's ✓ moves to the next box.
/// It doesn't open the keyboard just because it got the focus.
class _RemoteField extends StatefulWidget {
  final TextEditingController controller;
  final bool obscure, autofocus;
  final TextInputAction action;
  final InputDecoration decoration;
  final VoidCallback? onDone;
  const _RemoteField({
    required this.controller,
    required this.obscure,
    required this.autofocus,
    required this.action,
    required this.decoration,
    this.onDone,
  });

  @override
  State<_RemoteField> createState() => _RemoteFieldState();
}

class _RemoteFieldState extends State<_RemoteField> {
  static final bool _tv = Platform.isAndroid;
  late final FocusNode _node = FocusNode(onKeyEvent: _onKey);
  bool _typing = !_tv;

  @override
  void initState() {
    super.initState();
    _node.addListener(() {
      if (!_node.hasFocus && _tv && _typing) setState(() => _typing = false);
    });
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  void _startTyping() {
    if (!_typing) setState(() => _typing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _node.requestFocus();
      SystemChannels.textInput.invokeMethod('TextInput.show');
    });
  }

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      n.nextFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      n.previousFocus();
      return KeyEventResult.handled;
    }
    if (_tv && (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.gameButtonA)) {
      _startTyping();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      focusNode: _node,
      obscureText: widget.obscure,
      autofocus: widget.autofocus,
      readOnly: !_typing,
      showCursor: _typing,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: widget.action,
      keyboardType: widget.obscure ? TextInputType.visiblePassword : TextInputType.url,
      style: ts(16),
      cursorColor: TP.orange,
      decoration: widget.decoration,
      onTap: _startTyping,
      onSubmitted: (_) {
        if (_tv) setState(() => _typing = false);
        if (widget.onDone != null) {
          widget.onDone!();
        } else {
          _node.nextFocus();
        }
      },
    );
  }
}
