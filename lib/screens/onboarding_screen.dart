import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _householdCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  bool _isCreate = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _householdCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final uid = await ref.read(currentUidProvider.future);
      final hhService = ref.read(householdServiceProvider);

      late final String hhId;
      if (_isCreate) {
        hhId = await hhService.createHousehold(
          uid: uid,
          householdName: _householdCtrl.text,
          username: _nameCtrl.text,
          timezone: DateTime.now().timeZoneName,
        );
      } else {
        hhId = await hhService.joinHousehold(
          uid: uid,
          rawCode: _codeCtrl.text,
          username: _nameCtrl.text,
        );
      }
      await ref.read(activeHouseholdIdProvider.notifier).setHousehold(hhId);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          Icons.home_work_rounded,
                          size: 48,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Household Chores',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Zero-email family accountability',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _nameCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Your Display Name',
                            hintText: 'e.g. Mom, Dad, Alex',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Enter your display name'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: true,
                              label: Text('Create Group'),
                              icon: Icon(Icons.add_home),
                            ),
                            ButtonSegment(
                              value: false,
                              label: Text('Join with Code'),
                              icon: Icon(Icons.group_add),
                            ),
                          ],
                          selected: {_isCreate},
                          onSelectionChanged: (s) =>
                              setState(() => _isCreate = s.first),
                        ),
                        const SizedBox(height: 16),
                        if (_isCreate)
                          TextFormField(
                            controller: _householdCtrl,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Household Name',
                              hintText: 'e.g. Home',
                              border: OutlineInputBorder(),
                            ),
                            validator: (v) => _isCreate &&
                                    (v == null || v.trim().isEmpty)
                                ? 'Enter a household name'
                                : null,
                          )
                        else
                          TextFormField(
                            controller: _codeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: '6-Character Invite Code',
                              hintText: 'e.g. FAM-84X',
                              border: OutlineInputBorder(),
                            ),
                            validator: (v) {
                              if (_isCreate) return null;
                              final clean = (v ?? '')
                                  .trim()
                                  .toUpperCase()
                                  .replaceAll(RegExp(r'[^A-Z0-9]'), '');
                              return clean.length == 6
                                  ? null
                                  : 'Enter the 6-character code';
                            },
                          ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  _isCreate
                                      ? 'Create Household'
                                      : 'Join Household',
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
    );
  }
}
