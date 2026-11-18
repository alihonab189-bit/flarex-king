#!/usr/bin/env python3
"""Task 20 — about_screen.dart Razorpay removal (marker-based, assert-once)."""
import sys

P = '/home/z/my-project/reelzo/lib/features/settings/about_screen.dart'
src = open(P, encoding='utf-8').read()


def cut(marker_start, marker_end_inclusive=None, replace_with=''):
    """Delete [marker_start .. marker_end_inclusive] (or just marker_start)."""
    global src
    assert src.count(marker_start) == 1, f'start not unique: {marker_start!r} ({src.count(marker_start)})'
    i = src.index(marker_start)
    if marker_end_inclusive is None:
        j = i + len(marker_start)
    else:
        assert src.count(marker_end_inclusive) == 1, f'end not unique: {marker_end_inclusive!r}'
        j = src.index(marker_end_inclusive, i) + len(marker_end_inclusive)
    src = src[:i] + replace_with + src[j:]


# 0) duplicate reelzo_theme import
src = src.replace(
    "import '../../core/theme/reelzo_theme.dart';\n"
    "import '../../core/theme/reelzo_theme.dart';\n",
    "import '../../core/theme/reelzo_theme.dart';\n", 1)

# 1) RAZORPAY GATEWAY heading .. up to the Save button (exclusive end)
BTN = ("                SizedBox(\n"
       "                  width: double.infinity,\n"
       "                  child: FilledButton.icon(")
assert src.count(BTN) == 1, f'button marker not unique ({src.count(BTN)})'
cut(
    "                const Text('RAZORPAY GATEWAY',",
    BTN,
    replace_with=BTN)

# 2) razorpay key save inside onPressed
cut(
    "                        final k = keyCtl.text.trim();\n"
    "                        if (k.isNotEmpty) {\n"
    "                          await RzRazorpay.setKeys(\n"
    "                              keyId: k, secret: secretCtl.text);\n"
    "                        }\n")

# 3) razorpay catch clause
cut(
    "                      } on RzRazorpayException catch (e) {\n"
    "                        setSheet(() => error = e.message);\n"
    "                        return;\n")

# 4) remove-Razorpay-keys trailing button
cut(
    "                if (rzKey.isNotEmpty) ...[\n"
    "                  const SizedBox(height: 4),\n"
    "                  SizedBox(\n"
    "                    width: double.infinity,\n"
    "                    child: TextButton(\n"
    "                      onPressed: () async {\n"
    "                        await RzRazorpay.clearKeys();\n"
    "                        if (sheetCtx.mounted) Navigator.pop(sheetCtx);\n"
    "                      },\n"
    "                      child: const Text(\n"
    "                          'Remove Razorpay keys (top-ups fall back to UPI)',\n"
    "                          style: TextStyle(\n"
    "                              color: RzColors.textTertiary,\n"
    "                              fontWeight: FontWeight.w700)),\n"
    "                    ),\n"
    "                  ),\n"
    "                ],\n")

open(P, 'w', encoding='utf-8').write(src)
print('about_screen.dart cleaned')
print('RzRazorpay refs left:', src.count('RzRazorpay'))
print('keyCtl refs left:', src.count('keyCtl'))
