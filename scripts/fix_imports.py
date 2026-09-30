#!/usr/bin/env python3
"""Fix systemic import issues across the Reelzo codebase."""
import os
import re

ROOT = "/home/z/my-project/reelzo/lib"

RULES = [
    (r"\bsnackbar\(", "core/router/app_router.dart"),
    (r"\bopenCreateSheet\(", "core/router/app_router.dart"),
    (r"\bRzTheme\b", "core/theme/reelzo_theme.dart"),
    (r"\bRzColors\b", "core/theme/app_colors.dart"),
    (r"\bGlassCard\b", "widgets/glass_card.dart"),
    (r"\bAccountType\b", "models/user_model.dart"),
    (r"\bsuggestedUsersProvider\b", "providers/feed_providers.dart"),
    (r"\bVerifiedBadge\b", "widgets/app_avatar.dart"),
    (r"\bAppAvatar\b", "widgets/app_avatar.dart"),
    (r"\bEmptyState\b", "widgets/common.dart"),
    (r"\bSectionHeader\b", "widgets/common.dart"),
    (r"\bShimmer\b", "widgets/common.dart"),
    (r"\bGradientButton\b", "widgets/gradient_button.dart"),
    (r"\bGhostButton\b", "widgets/gradient_button.dart"),
    (r"\bMediaGrid\b", "widgets/media_grid.dart"),
    (r"\bmediaImage\b", "widgets/media_grid.dart"),
]

SKIP_FILES = {
    "core/router/app_router.dart",
    "core/theme/reelzo_theme.dart",
    "core/theme/app_colors.dart",
    "widgets/glass_card.dart",
    "widgets/app_avatar.dart",
    "widgets/common.dart",
    "widgets/gradient_button.dart",
    "widgets/media_grid.dart",
    "widgets/charts.dart",
    "widgets/hearts_overlay.dart",
    "models/user_model.dart",
}

def depth_prefix(rel_dir):
    if rel_dir == ".":
        return ""
    return "../" * (len(rel_dir.split(os.sep)))

fixed = 0
for dirpath, _, files in os.walk(ROOT):
    for fn in files:
        if not fn.endswith(".dart"):
            continue
        full = os.path.join(dirpath, fn)
        rel = os.path.relpath(full, ROOT)
        if rel in SKIP_FILES:
            continue
        with open(full) as f:
            src = f.read()
        rel_dir = os.path.relpath(os.path.dirname(full), ROOT)
        prefix = depth_prefix(rel_dir)
        additions = []
        for pattern, target in RULES:
            if not re.search(pattern, src):
                continue
            imp_path = prefix + target
            imp_line = f"import '{imp_path}';"
            # skip if already imported (match basename import)
            base = f"/{target}';"
            if any(base in line for line in src.splitlines() if line.startswith("import")):
                continue
            additions.append(imp_line)
        if additions:
            # insert after the last import line, keeping order stable
            lines = src.splitlines()
            last_import = 0
            for i, line in enumerate(lines):
                if line.startswith("import "):
                    last_import = i
            for a in sorted(additions):
                lines.insert(last_import + 1, a)
                last_import += 1
            with open(full, "w") as f:
                f.write("\n".join(lines) + "\n")
            fixed += 1
            print(f"fixed {rel}: {len(additions)} imports")

print(f"\n{fixed} files patched")
