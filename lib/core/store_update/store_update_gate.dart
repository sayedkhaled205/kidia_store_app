import 'dart:async';

import 'package:flutter/material.dart';

import 'store_update.dart';

/// Lives above the router, so opening a deep link, tapping outside or
/// popping a route cannot dismiss a confirmed update.
class StoreUpdateGate extends StatefulWidget {
  const StoreUpdateGate({
    super.key,
    required this.child,
    this.check = StoreUpdate.check,
    this.open = StoreUpdate.open,
  });

  final Widget child;
  final Future<StoreCheck?> Function() check;
  final Future<bool> Function(Uri) open;

  @override
  State<StoreUpdateGate> createState() => _StoreUpdateGateState();
}

class _StoreUpdateGateState extends State<StoreUpdateGate>
    with WidgetsBindingObserver {
  Timer? _timer;
  final _confirmed = ConfirmedUpdate();
  bool _restoring = true;
  Uri? _target;
  bool _checking = false;
  bool _opening = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_restore());
  }

  Future<void> _restore() async {
    Uri? saved;
    try {
      saved = await _confirmed.restore().timeout(const Duration(seconds: 2));
    } catch (_) {
      // A local preferences failure is not an update signal.
    }
    if (!mounted) return;
    setState(() {
      _target = saved;
      _restoring = false;
    });
    await _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
    } else {
      _timer?.cancel();
    }
  }

  Future<void> _refresh() async {
    if (_restoring || _checking) return;
    _checking = true;
    _timer?.cancel();
    try {
      final check = await widget.check().timeout(const Duration(seconds: 8));
      if (!mounted || check == null || check.url == _target) return;
      if (check.url != null) FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _target = check.url;
        _failed = false;
      });
      await _confirmed.save(check.url);
    } catch (_) {
      // Never infer availability from a timeout. Keep a confirmed gate
      // across store round trips until a definite status is returned.
    } finally {
      _checking = false;
      if (mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _timer = Timer(const Duration(minutes: 10), _refresh);
      }
    }
  }

  Future<void> _update() async {
    final url = _target;
    if (_opening || url == null) return;
    setState(() {
      _opening = true;
      _failed = false;
    });
    var opened = false;
    try {
      opened = await widget.open(url).timeout(const Duration(seconds: 8));
    } catch (_) {
      // A missing or disabled store must leave a working retry button.
    } finally {
      if (mounted) {
        setState(() {
          _opening = false;
          _failed = !opened && _target == url;
        });
        if (!opened) unawaited(_refresh());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = _target != null;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        AbsorbPointer(
          absorbing: locked || _restoring,
          child: ExcludeFocus(
            excluding: locked || _restoring,
            child: ExcludeSemantics(
              excluding: locked || _restoring,
              child: widget.child,
            ),
          ),
        ),
        if (locked) ...[
          const ModalBarrier(dismissible: false, color: Color(0x990C1823)),
          SafeArea(
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: ar ? 'تحديث التطبيق' : 'App update',
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 384),
                    child: Material(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(24),
                      elevation: 10,
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            CircleAvatar(
                              radius: 30,
                              backgroundColor: colors.primaryContainer,
                              foregroundColor: colors.onPrimaryContainer,
                              child: const Icon(
                                Icons.system_update_rounded,
                                size: 32,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              ar ? 'تحديث جديد متاح' : 'Update available',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              ar
                                  ? 'حدّث التطبيق عشان تكمّل التسوق.'
                                  : 'Update the app to continue shopping.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (_failed) ...[
                              const SizedBox(height: 12),
                              Text(
                                ar
                                    ? 'تعذّر فتح المتجر. حاول تاني.'
                                    : 'Couldn’t open the store. Please try again.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.error,
                                ),
                              ),
                            ],
                            const SizedBox(height: 22),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 50),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: _opening ? null : _update,
                              child: Text(
                                ar ? 'تحديث الآن' : 'Update now',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily:
                                      theme.textTheme.titleMedium?.fontFamily,
                                  fontFamilyFallback: theme
                                      .textTheme
                                      .titleMedium
                                      ?.fontFamilyFallback,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
