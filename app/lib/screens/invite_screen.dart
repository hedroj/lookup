import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/api_client.dart';
import '../providers/app_providers.dart';
import '../services/invite_access.dart';
import '../theme/app_theme.dart';
import '../utils/user_errors.dart';

/// Asks the server whose invite a key is. Tests replace it.
final inviteNameProvider = Provider<Future<String> Function(String key)>(
  (ref) => (key) => LookupApi(userId: '', inviteKey: key).inviteName(),
);

/// Opens an invite link, or asks for one when the server does not accept this device.
class InviteScreen extends ConsumerStatefulWidget {
  const InviteScreen({super.key, this.linkKey});

  final String? linkKey;

  @override
  ConsumerState<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends ConsumerState<InviteScreen> {
  final _link = TextEditingController();
  bool _checking = false;
  String? _error;

  /// Waits for a yes, because this device already uses another invite.
  ({String key, String name})? _switchTo;

  @override
  void initState() {
    super.initState();
    final key = widget.linkKey;
    if (key == null) return;
    _link.text = key;
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_checking || !mounted) return;
    final key = inviteKeyFrom(_link.text);
    if (key == null) {
      setState(() => _error = 'Paste the whole invite link you were sent.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final saved = (await ref.read(identityProvider.future)).inviteKey;
      final name = await ref.read(inviteNameProvider)(key);
      if (!mounted) return;
      if (saved != null && saved != key && !inviteAccess.denied) {
        setState(() {
          _checking = false;
          _switchTo = (key: key, name: name);
        });
        return;
      }
      await _use(key);
    } catch (e, st) {
      logAppError('invite', e, st);
      if (!mounted) return;
      final refused = e is DioException && e.response?.statusCode == 401;
      setState(() {
        _checking = false;
        _error = refused
            ? 'This invite link no longer works. Ask for a new one.'
            : userErrorMessage(e, fallback: "Couldn't open the invite. Try again.");
      });
    }
  }

  Future<void> _use(String key) async {
    await acceptInvite(ref, key);
    if (mounted) _goHome();
  }

  /// Replaces the address, so the private key does not stay in it.
  void _goHome() => Router.neglect(context, () => context.go('/'));

  @override
  Widget build(BuildContext context) {
    final switchTo = _switchTo;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(20),
              children: switchTo == null ? _askForLink() : _confirmSwitch(switchTo),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _askForLink() => [
        const _Title('Lookup is invite only'),
        const Text(
          'Open the private link you were sent, or paste it here.',
          style: TextStyle(color: lookupMuted, height: 1.45),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _link,
          enabled: !_checking,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _open(),
          decoration: InputDecoration(
            hintText: 'Invite link',
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _checking ? null : _open,
          child: Text(_checking ? 'Checking…' : 'Open Lookup'),
        ),
      ];

  List<Widget> _confirmSwitch(({String key, String name}) to) => [
        _Title('Switch to ${to.name}?'),
        const Text(
          'This device already uses another invite. Switching shows the watchers and '
          'deals of this one instead.',
          style: TextStyle(color: lookupMuted, height: 1.45),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: () => _use(to.key), child: const Text('Switch')),
        const SizedBox(height: 8),
        TextButton(onPressed: _goHome, child: const Text('Keep the current one')),
      ];
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      );
}
