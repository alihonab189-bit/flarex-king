import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/router/app_router.dart';
import '../../core/utils/media_picker.dart';
import '../../data/demo/demo_data.dart';
import '../../widgets/rz_media.dart';

/// Verification — request the blue badge. Writes the REAL persisted
/// DemoData.I.verificationRequest ({status, category, submittedAt}).
/// While a request is pending, the form is replaced by a status chip.
class VerificationScreen extends ConsumerStatefulWidget {
  const VerificationScreen({super.key});

  @override
  ConsumerState<VerificationScreen> createState() =>
      _VerificationScreenState();
}

class _VerificationScreenState extends ConsumerState<VerificationScreen> {
  static const _categories = [
    'Creator',
    'Business',
    'Public figure',
    'Other',
  ];

  String _category = _categories.first;
  String? _idPath; // locally picked ID document (photo)
  bool _busy = false;

  Map<String, dynamic>? get _request => DemoData.I.verificationRequest;

  Future<void> _pickId() async {
    final pick = await RzMediaPicker.pickWithSheet(context);
    if (pick != null && !pick.isVideo) {
      setState(() => _idPath = pick.path);
    }
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    DemoData.I.verificationRequest = {
      'status': 'Pending',
      'category': _category,
      'submittedAt': DateTime.now().toIso8601String(),
      if (_idPath != null) 'idPath': _idPath,
    };
    // v4.4.0: no artificial delay, no approval promise that nothing can
    // fulfil — the request is stored and clearly labelled as a request.
    if (!mounted) return;
    setState(() => _busy = false);
    snackbar(context,
        'Request saved on this device — verification opens with the next update 🛡️');
  }

  String _fmtDate(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return 'recently';
    return '${d.day}/${d.month}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final req = _request;

    return Scaffold(
      appBar: AppBar(title: const Text('Request verification')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
        children: [
          const Row(
            children: [
              Icon(Icons.verified_rounded, color: RzColors.accent, size: 26),
              SizedBox(width: 10),
              Expanded(
                child: Text('Get the blue badge',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: RzColors.textPrimary)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Verified badges help people confirm the authenticity of notable '
            'accounts. Choose the category that fits you — your request is '
            'kept on your device and submitted automatically once reviews '
            'open.',
            style: TextStyle(
                fontSize: 12.5,
                color: RzColors.textSecondary,
                height: 1.6),
          ),
          const SizedBox(height: 24),

          if (req != null) ...[
            // ── A request already exists → status, not the form.
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: RzColors.brandAmber.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(RzTheme.rXl),
                border:
                    Border.all(color: RzColors.brandAmber.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: RzColors.brandAmber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text('${req['status']}',
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: RzColors.brandAmber,
                                letterSpacing: 0.5)),
                      ),
                      const Spacer(),
                      Text('Submitted ${_fmtDate('${req['submittedAt'] ?? ''}')}',
                          style: const TextStyle(
                              fontSize: 11.5,
                              color: RzColors.textSecondary)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Category: ${req['category']}',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: RzColors.textPrimary)),
                  const SizedBox(height: 6),
                  const Text(
                    'Your request stays saved here. You can submit a new '
                    'request any time if your details change.',
                    style: TextStyle(
                        fontSize: 12,
                        color: RzColors.textSecondary,
                        height: 1.5),
                  ),
                ],
              ),
            ),
          ] else ...[
            // ── Fresh request form.
            const Text('CATEGORY',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: RzColors.textTertiary)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(RzTheme.rLg),
                border: Border.all(color: RzColors.stroke),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _category,
                  isExpanded: true,
                  dropdownColor: RzColors.backgroundElev,
                  items: [
                    for (final c in _categories)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => setState(() => _category = v ?? _category),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text('PROOF OF IDENTITY',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: RzColors.textTertiary)),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _pickId,
              child: Container(
                height: 140,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: RzColors.surface,
                  borderRadius: BorderRadius.circular(RzTheme.rLg),
                  border: Border.all(
                      color: _idPath == null
                          ? RzColors.stroke
                          : RzColors.accent.withValues(alpha: 0.5)),
                ),
                child: _idPath != null
                    ? RzMediaImage(src: _idPath!, fit: BoxFit.cover)
                    : const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.badge_outlined,
                              size: 32, color: RzColors.accent),
                          SizedBox(height: 8),
                          Text('Upload a photo of your ID',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: RzColors.textSecondary)),
                          Text('Stays on your device · optional',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  color: RzColors.textTertiary)),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 26),
            SizedBox(
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: RzColors.brandViolet,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(100)),
                ),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Submit request',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
