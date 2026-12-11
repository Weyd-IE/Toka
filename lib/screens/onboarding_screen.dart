import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../services/household_service.dart';
import '../theme/toka_theme.dart';
import '../widgets/toka_widgets.dart';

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

  // Advanced create-group options (collapsed by default)
  int _maxMembers = 10;
  bool _enablePoints = false;
  bool _allowMembersCreateEvents = true;

  // Idempotency tokens for the current creation attempt so retries/network
  // hiccups never register duplicate groups in Firebase.
  String? _pendingHouseholdId;
  String? _pendingInviteCode;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _householdCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _resetIdempotencyTokens() {
    _pendingHouseholdId = null;
    _pendingInviteCode = null;
  }

  List<String> _advancedHighlights() {
    final items = <String>[];
    if (_maxMembers != 10) items.add('Max $_maxMembers members');
    if (_enablePoints) items.add('Points enabled');
    if (!_allowMembersCreateEvents) items.add('Admin-only events');
    return items;
  }

  Future<void> _submit() async {
    if (_busy) return;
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
        _pendingHouseholdId ??= hhService.allocateHouseholdId();
        _pendingInviteCode ??= HouseholdService.generateInviteCode();

        hhId = await hhService.createHousehold(
          uid: uid,
          householdName: _householdCtrl.text,
          username: _nameCtrl.text,
          timezone: DateTime.now().timeZoneName,
          maxMembers: _maxMembers,
          enablePoints: _enablePoints,
          allowMembersCreateEvents: _allowMembersCreateEvents,
          idempotentHouseholdId: _pendingHouseholdId,
          idempotentInviteCode: _pendingInviteCode,
        );
      } else {
        hhId = await hhService.joinHousehold(
          uid: uid,
          rawCode: _codeCtrl.text,
          username: _nameCtrl.text,
        );
      }

      _resetIdempotencyTokens();
      ref.read(sessionNoticeProvider.notifier).clear();
      await ref.read(activeHouseholdIdProvider.notifier).setHousehold(hhId);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notice = ref.watch(sessionNoticeProvider);

    return Scaffold(
      body: SketchPaperBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TokaLogo(size: 64),
                    const SizedBox(height: 10),
                    Text(
                      'Welcome to Toka',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Shared chores and family plans in one warm place — no email required.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: TokaColors.inkMedium,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(
                      width: 120,
                      child: SketchWavyDivider(
                        color: TokaColors.crayonOrange,
                        strokeWidth: 1.8,
                      ),
                    ),
                    if (notice != null && notice.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: TokaColors.warningContainer,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: TokaColors.warning.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              color: TokaColors.warning,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                notice,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: TokaColors.ink,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => ref
                                  .read(sessionNoticeProvider.notifier)
                                  .clear(),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SketchBox(
                      color: TokaColors.cardSurface,
                      showTape: true,
                      padding: const EdgeInsets.all(22),
                      child: Form(
                          key: _formKey,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextFormField(
                                controller: _nameCtrl,
                                enabled: !_busy,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'Your Display Name',
                                  hintText: 'e.g. Mom, Dad, Alex',
                                  prefixIcon: Icon(Icons.person_outline_rounded),
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                        ? 'Enter your display name'
                                        : null,
                              ),
                              const SizedBox(height: 16),
                              SegmentedButton<bool>(
                                segments: const [
                                  ButtonSegment(
                                    value: true,
                                    label: Text('Create Group'),
                                    icon: Icon(Icons.add_home_rounded),
                                  ),
                                  ButtonSegment(
                                    value: false,
                                    label: Text('Join with Code'),
                                    icon: Icon(Icons.group_add_rounded),
                                  ),
                                ],
                                selected: {_isCreate},
                                onSelectionChanged: _busy
                                    ? null
                                    : (s) => setState(() {
                                          _isCreate = s.first;
                                          _error = null;
                                        }),
                              ),
                              const SizedBox(height: 16),
                              if (_isCreate) ...[
                                TextFormField(
                                  controller: _householdCtrl,
                                  enabled: !_busy,
                                  textCapitalization: TextCapitalization.words,
                                  onChanged: (_) => _resetIdempotencyTokens(),
                                  decoration: const InputDecoration(
                                    labelText: 'Household Name',
                                    hintText: 'e.g. The Rivera Family',
                                    prefixIcon: Icon(Icons.home_outlined),
                                  ),
                                  validator: (v) => _isCreate &&
                                          (v == null || v.trim().isEmpty)
                                      ? 'Enter a household name'
                                      : null,
                                ),
                                const SizedBox(height: 14),
                                TokaAdvancedSection(
                                  title: 'Advanced',
                                  subtitle:
                                      'Member limit, points mode & calendar permissions',
                                  activeHighlights: _advancedHighlights(),
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('Max Members'),
                                        Text(
                                          '$_maxMembers',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: TokaColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Slider(
                                      min: 2,
                                      max: 20,
                                      divisions: 18,
                                      value: _maxMembers.toDouble(),
                                      onChanged: _busy
                                          ? null
                                          : (v) => setState(
                                                () => _maxMembers = v.round(),
                                              ),
                                    ),
                                    SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text('Enable Points & Rewards'),
                                      subtitle: const Text(
                                        'Track points for completed chores',
                                      ),
                                      value: _enablePoints,
                                      onChanged: _busy
                                          ? null
                                          : (v) => setState(
                                                () => _enablePoints = v,
                                              ),
                                    ),
                                    SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text(
                                        'Members Can Add Calendar Events',
                                      ),
                                      subtitle: const Text(
                                        'Turn off so only Admins add shared events',
                                      ),
                                      value: _allowMembersCreateEvents,
                                      onChanged: _busy
                                          ? null
                                          : (v) => setState(
                                                () =>
                                                    _allowMembersCreateEvents =
                                                        v,
                                              ),
                                    ),
                                  ],
                                ),
                              ] else
                                TextFormField(
                                  controller: _codeCtrl,
                                  enabled: !_busy,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  decoration: const InputDecoration(
                                    labelText: '6-Character Invite Code',
                                    hintText: 'e.g. FAM-84X',
                                    prefixIcon: Icon(Icons.vpn_key_outlined),
                                  ),
                                  validator: (v) {
                                    if (_isCreate) return null;
                                    final clean = HouseholdService.normalizeCode(
                                      v ?? '',
                                    );
                                    return clean.length == 6
                                        ? null
                                        : 'Enter the 6-character code';
                                  },
                                ),
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: TokaColors.dangerContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(
                                      color: TokaColors.danger,
                                      fontSize: 13,
                                    ),
                                  ),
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
                                          strokeWidth: 2.2,
                                          color: Colors.white,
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
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
