#!/usr/bin/env python3
"""Cheap static checks for mistakes the CI compiler would otherwise catch late (or never).

1. Memberwise initializers of the project's structs: labels in declaration order, required ones present.
2. Every widget kind is described in KindCatalog, and each V2 kind belongs to exactly one WidgetGroup.
3. `switch kind` blocks in DataNeeds cover every kind.
4. Release safety: the DEBUG Premium unlock is only referenced inside `#if DEBUG`.
5. Privacy manifest: every "required reason" API the code uses is declared in Shared/PrivacyInfo.xcprivacy.
6. App icons: every icon offered in « Icône de l'app » has its icon set and its preview in the asset catalog.
7. FinanceKit: the switch ArdaneFinanceKit is on only with Apple's entitlement (otherwise the app would close).
8. API keys: the keys read from the Info.plist stay empty in the project (public repository).
9. Warning only: when every staged file is a .md file, the push will not start the CI (paths-ignore "**.md"),
   whatever tag the commit message carries.
10. Wallpapers: every one was looked at since its last change (scripts/wallpapers_review.py): no subject cut by an edge.

Usage: python3 scripts/check_swift.py  (exit code 1 when something is wrong)
"""
import os
import plistlib
import re
import sys

if os.name == "nt" and not sys.flags.utf8_mode:  # Windows reads files as cp1252 by default; the project is UTF-8
    import subprocess
    sys.exit(subprocess.call([sys.executable, "-X", "utf8"] + sys.argv))

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCES = ["App", "Shared", "Widgets", "Tests"]
problems = []


def swift_files():
    for folder in SOURCES:
        for base, _, files in os.walk(os.path.join(ROOT, folder)):
            for name in files:
                if name.endswith(".swift"):
                    yield os.path.join(base, name)


FILES = {os.path.normpath(path): open(path, encoding="utf-8").read() for path in swift_files()}


def strip_comments(text):
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.sub(r"//[^\n]*", "", text)


# ---------------------------------------------------------------- 1. memberwise inits

def block_after(text, start):
    """Returns the text inside the braces that open at or after `start`."""
    open_index = text.index("{", start)
    depth = 0
    for index in range(open_index, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[open_index + 1:index]
    return ""


def stored_properties(body):
    """Top-level stored properties of a struct body: (name, has_default)."""
    props = []
    depth = 0
    line_start = 0
    for index, char in enumerate(body + "\n"):
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
        elif char == "\n":
            line = body[line_start:index]
            line_start = index + 1
            if depth != 0:
                continue
            stripped = line.strip()
            match = re.match(r"^((?:@\w+(?:\([^)]*\))?\s+)*)(?:(?:private|fileprivate|public|internal)(?:\(set\))?\s+)*(var|let)\s+(\w+)\s*(:\s*([^={]+))?(=.*)?$", stripped)
            if not match or stripped.startswith("static") or " static " in stripped:
                continue
            attrs, kind, name, _, type_text, default = match.groups()
            if re.search(r"@(Environment|EnvironmentObject|FocusState|Namespace|ScaledMetric|AppStorage|Query)\b", attrs or ""):
                continue
            if "{" in stripped and "=" not in stripped:
                continue  # computed property
            type_text = (type_text or "").strip()
            has_default = default is not None or (kind == "var" and type_text.endswith("?")) or "@State" in (attrs or "")
            if kind == "let" and default is not None:
                continue  # not part of the memberwise init
            props.append((name, has_default, "->" in type_text))
    return props


def struct_definitions():
    result = {}
    custom_init = set()
    for path, text in FILES.items():
        clean = strip_comments(text)
        for match in re.finditer(r"\bstruct\s+(\w+)\s*(?::[^{]*)?\{", clean):
            name = match.group(1)
            body = block_after(clean, match.start())
            # Explicit inits remove the memberwise one (unless declared in an extension).
            top = re.sub(r"\{[^{}]*\}", "", body)
            has_init = re.search(r"^\s*(?:public\s+)?init\s*\(", body, flags=re.M) is not None
            props = stored_properties(body)
            if name in result:
                continue
            result[name] = props
            if has_init:
                custom_init.add(name)
    return result, custom_init


def split_arguments(text):
    args, depth, current, quote = [], 0, "", False
    for index, char in enumerate(text):
        if char == '"' and (index == 0 or text[index - 1] != "\\"):
            quote = not quote
        if not quote:
            if char in "([{":
                depth += 1
            elif char in ")]}":
                depth -= 1
            elif char == "," and depth == 0:
                args.append(current)
                current = ""
                continue
        current += char
    if current.strip():
        args.append(current)
    return args


def call_arguments(text, open_index):
    depth, quote = 0, False
    for index in range(open_index, len(text)):
        char = text[index]
        if char == '"' and text[index - 1] != "\\":
            quote = not quote
        if quote:
            continue
        if char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth == 0:
                return text[open_index + 1:index]
    return None


def check_memberwise():
    structs, custom = struct_definitions()
    checked = 0
    # Compiled once: with a thousand structs the `re` cache (512 patterns) would recompile every pattern for every file.
    patterns = {name: re.compile(r"(?<![\w.])" + name + r"\(") for name, props in structs.items() if name not in custom and props}
    for path, text in FILES.items():
        clean = strip_comments(text)
        for name, props in structs.items():
            if name in custom or not props or name + "(" not in clean:
                continue
            for match in patterns[name].finditer(clean):
                before = clean[max(0, match.start() - 12):match.start()]
                if re.search(r"(struct|enum|func|extension|case)\s*$", before):
                    continue
                inner = call_arguments(clean, match.end() - 1)
                if inner is None or not inner.strip():
                    continue
                labels = []
                for arg in split_arguments(inner):
                    label = re.match(r"\s*(\w+)\s*:(?!:)", arg)
                    if not label:
                        labels = None
                        break
                    labels.append(label.group(1))
                if labels is None:
                    continue  # positional call: not a memberwise init
                names = [p[0] for p in props]
                close = match.end() - 1 + len(inner) + 2
                trailing = clean[close:close + 3].strip().startswith("{")
                if any(label not in names for label in labels):
                    continue  # another initializer (from an extension or a protocol)
                checked += 1
                positions = [names.index(label) for label in labels]
                line = clean[:match.start()].count("\n") + 1
                where = f"{os.path.relpath(path, ROOT)}:{line}"
                if positions != sorted(positions):
                    problems.append(f"{where}: {name}(...) labels out of order: {labels} (declared {names})")
                missing = [p for p, has_default, is_closure in props if not has_default and p not in labels and not (trailing and is_closure)]
                if missing:
                    problems.append(f"{where}: {name}(...) missing {missing}")
    return checked


# ---------------------------------------------------------------- 2-3. kinds

def enum_cases(text, enum_name):
    match = re.search(r"enum\s+" + enum_name + r"\b[^{]*\{", text)
    body = block_after(text, match.start())
    cases = []
    for line in body.splitlines():
        line = line.strip()
        if line.startswith("case ") and "(" not in line.split("//")[0]:
            cases += [c.strip() for c in line[5:].split("//")[0].split(",") if c.strip()]
        if line.startswith("var ") or line.startswith("static ") or line.startswith("func "):
            break
    return cases


def check_kinds():
    kind_text = strip_comments(FILES[os.path.normpath(os.path.join(ROOT, "Shared/Model/WidgetKind.swift"))])
    kinds = enum_cases(kind_text, "WidgetKind")
    catalog = strip_comments(FILES[os.path.normpath(os.path.join(ROOT, "Shared/Model/KindCatalog.swift"))])
    described = re.findall(r"KindInfo\(kind:\s*\.(\w+)", catalog)
    for kind in kinds:
        if described.count(kind) != 1:
            problems.append(f"KindCatalog describes .{kind} {described.count(kind)} times")
    original = ["clock", "calendar", "worldClock", "progress", "countdown", "yearDots", "tasks", "habits", "focus", "upNext", "note", "crypto", "moneyFlow", "hydration", "photos", "quote"]
    group_path = os.path.normpath(os.path.join(ROOT, "Shared/Model/WidgetGroup.swift"))
    if group_path in FILES:
        groups = strip_comments(FILES[group_path])
        body = groups[groups.index("var kinds: [WidgetKind]"):groups.index("var flagship")]
        grouped = re.findall(r"\.(\w+)", body)
        for kind in kinds:
            if kind in original:
                continue
            if grouped.count(kind) != 1:
                problems.append(f"WidgetGroup lists .{kind} {grouped.count(kind)} times")
    needs_path = os.path.normpath(os.path.join(ROOT, "Shared/Data/DomainData.swift"))
    if needs_path in FILES:
        text = strip_comments(FILES[needs_path])
        body = text[text.index("static func needs(for kind"):text.index("extension PayloadLoader")]
        covered = re.findall(r"\.(\w+)", " ".join(line for line in body.splitlines() if line.strip().startswith("case ")))
        for kind in kinds:
            if kind not in covered:
                problems.append(f"DataNeeds.needs does not handle .{kind}")
    return len(kinds)


# ---------------------------------------------------------------- 4. release safety

def check_release_safety():
    guarded = ["DebugPremium", "isDebugPremiumOn", "setDebugPremium", "ScreenshotMode", "WidgetGalleryView", "SetupGalleryView", "MarketingView", "SignedEntitlements", "StudioGalleryView",
               "AdExport", "ScanFrameScreenshot", "ScanFrameScreenshotStage", "AdScreens"]
    # Each level: [code here is DEBUG only, its #else is DEBUG only]. Only `#if DEBUG` (or `DEBUG && …`) guards
    # its branch and only `#if !DEBUG` guards its #else; any other condition guards neither (the #else of
    # `#if os(iOS)` is not DEBUG), and an #elseif is judged on its own condition.
    def debug_only(condition):
        return re.search(r"(?<![!\w])DEBUG\b", condition) is not None and "||" not in condition

    def not_debug_only(condition):
        return re.fullmatch(r"\s*!\s*DEBUG\s*", condition) is not None

    for path, text in FILES.items():
        depth_stack = []
        for number, line in enumerate(text.splitlines(), 1):
            stripped = line.strip()
            if stripped.startswith("#elseif"):
                if depth_stack:
                    depth_stack[-1] = [debug_only(stripped[len("#elseif"):].split("//")[0]), False]
                continue
            if stripped.startswith("#if"):
                condition = stripped[len("#if"):].split("//")[0]
                depth_stack.append([debug_only(condition), not_debug_only(condition)])
                continue
            if stripped.startswith("#else"):
                if depth_stack:
                    depth_stack[-1] = [depth_stack[-1][1], False]
                continue
            if stripped.startswith("#endif"):
                if depth_stack:
                    depth_stack.pop()
                continue
            code = stripped.split("//")[0]
            for name in guarded:
                if re.search(r"\b" + name + r"\b", code) and not any(level[0] for level in depth_stack):
                    problems.append(f"{os.path.relpath(path, ROOT)}:{number}: {name} used outside #if DEBUG")


def check_internal_premium():
    """INTERNAL_PREMIUM (Premium unlocked) comes only from the CI tag [interne], whose upload is « TestFlight
    Internal Only » (never the App Store): never in the project, and only with that export option."""
    pbx = open(os.path.join(ROOT, "Ardane.xcodeproj", "project.pbxproj"), encoding="utf8").read()
    if "INTERNAL_PREMIUM" in pbx:
        problems.append("Ardane.xcodeproj: INTERNAL_PREMIUM must never be set in the project (CI tag [interne] only)")
    workflow = open(os.path.join(ROOT, ".github", "workflows", "build.yml"), encoding="utf8").read()
    if "INTERNAL_PREMIUM" in workflow and "testFlightInternalTestingOnly" not in workflow:
        problems.append("build.yml: INTERNAL_PREMIUM without the « TestFlight Internal Only » export option")
    # Outside comments, the condition is named on one line only: the [interne] EXTRA=(…) of the archive step
    # (whatever the build setting: SWIFT_ACTIVE_COMPILATION_CONDITIONS, OTHER_SWIFT_FLAGS -D, GCC_PREPROCESSOR…).
    passing = [line.strip() for line in workflow.splitlines()
               if "INTERNAL_PREMIUM" in line and not line.strip().startswith("#")]
    if any(not line.startswith("EXTRA=(") for line in passing) or len(passing) > 1:
        problems.append("build.yml: INTERNAL_PREMIUM may only be passed by the [interne] EXTRA=(…) line")
    # Nor by a build configuration file or a shell script of the repository.
    for folder, extensions in (("Config", (".xcconfig", ".plist", ".entitlements")), ("scripts", (".sh",))):
        for directory, _, names in os.walk(os.path.join(ROOT, folder)):
            for name in names:
                path = os.path.join(directory, name)
                if not name.endswith(extensions):
                    continue
                try:
                    text = open(path, encoding="utf8", errors="ignore").read()
                except OSError:
                    continue
                if "INTERNAL_PREMIUM" in text:
                    relative = os.path.relpath(path, ROOT).replace(os.sep, "/")
                    problems.append(f"{relative}: INTERNAL_PREMIUM must come from the CI tag [interne] only")
    allowed = {"Shared/Model/Settings.swift", "App/Screens/Profile/ProfileView.swift"}
    for path, text in FILES.items():
        relative = os.path.relpath(path, ROOT).replace(os.sep, "/")
        if "INTERNAL_PREMIUM" in text and relative not in allowed:
            problems.append(f"{relative}: INTERNAL_PREMIUM is only allowed in Settings.swift and ProfileView.swift")


def check_api_keys():
    """The repository is public: the API keys the app can read from its Info.plist (CoinGecko, Finnhub) stay empty
    in the project and are placeholders in the plist. A real key would be public in the repository and in the app."""
    pbx = open(os.path.join(ROOT, "Ardane.xcodeproj", "project.pbxproj"), encoding="utf8").read()
    for name, value in re.findall(r"\b([A-Z0-9_]*API_KEY)\s*=\s*([^;]*);", pbx):
        if value.strip().strip('"') != "":
            problems.append(f"Ardane.xcodeproj: {name} must stay empty in the project (the repository is public)")
    info = plistlib.load(open(os.path.join(ROOT, "Config", "App-Info.plist"), "rb"))
    for key, value in info.items():
        if key.endswith("APIKey") and isinstance(value, str) and value and not re.fullmatch(r"\$\([A-Z0-9_]+\)", value):
            problems.append(f"Config/App-Info.plist: {key} must be a $(BUILD_SETTING) placeholder, never a key")


def check_privacy_manifest():
    """Apple refuses an upload whose code calls these APIs without a reason in the manifest
    (Shared/ is compiled into the app and the widget extension: the manifest goes into both)."""
    path = os.path.join(ROOT, "Shared", "PrivacyInfo.xcprivacy")
    try:
        manifest = plistlib.load(open(path, "rb"))
    except Exception as error:  # noqa: BLE001
        problems.append(f"Shared/PrivacyInfo.xcprivacy unreadable: {error}")
        return
    declared = {item.get("NSPrivacyAccessedAPIType"): item.get("NSPrivacyAccessedAPITypeReasons", [])
                for item in manifest.get("NSPrivacyAccessedAPITypes", [])}
    apis = {
        "NSPrivacyAccessedAPICategoryUserDefaults": r"\bUserDefaults\b|@AppStorage",
        "NSPrivacyAccessedAPICategoryFileTimestamp": r"\.(modificationDate|creationDate)\b|contentModificationDate|creationDateKey|\bgetattrlist\b",
        "NSPrivacyAccessedAPICategorySystemBootTime": r"\bsystemUptime\b|\bmach_absolute_time\b",
        "NSPrivacyAccessedAPICategoryDiskSpace": r"volumeAvailableCapacity|volumeTotalCapacity|systemFreeSize|systemSize\b",
        "NSPrivacyAccessedAPICategoryActiveKeyboards": r"\bactiveInputModes\b",
    }
    for category, pattern in apis.items():
        users = [os.path.relpath(p, ROOT) for p, text in FILES.items()
                 if not os.path.relpath(p, ROOT).startswith("Tests") and re.search(pattern, strip_comments(text))]
        if users and not declared.get(category):
            problems.append(f"PrivacyInfo.xcprivacy: {category} has no reason, used in {', '.join(users[:3])}")
    if manifest.get("NSPrivacyTracking") is not False:
        problems.append("PrivacyInfo.xcprivacy: NSPrivacyTracking must be false")


def check_app_icons():
    path = os.path.join(ROOT, "App", "Core", "AppIcons.swift")
    text = FILES.get(os.path.normpath(path), "")
    assets = re.findall(r'AppIconChoice\(asset: "([^"]+)"', text) + (["ArdaneIcon"] if "asset: main" in text else [])
    catalog = os.path.join(ROOT, "App", "Assets.xcassets")
    for asset in assets:
        if not os.path.isdir(os.path.join(catalog, f"{asset}.appiconset")):
            problems.append(f"AppIcons.swift: no icon set {asset}.appiconset in App/Assets.xcassets")
        if not os.path.isdir(os.path.join(catalog, "IconPreviews", f"IconPreview-{asset}.imageset")):
            problems.append(f"AppIcons.swift: no preview IconPreview-{asset} in App/Assets.xcassets/IconPreviews")
    return len(assets)


def check_button_label_tint():
    """In a Button with the default style, `.foregroundStyle(.primary|.secondary|.tertiary)` is the accent color
    (washed out), not black or gray. Use `Color.primary` / `Color.secondary`, `.buttonStyle(...)` or `.tint(.primary)`."""
    label_style = re.compile(r"\.foregroundStyle\(\.(primary|secondary|tertiary|quaternary)\)")
    for path, text in FILES.items():
        rel = os.path.relpath(path, ROOT)
        if not rel.startswith("App" + os.sep):
            continue
        lines = strip_comments(text).splitlines()
        for index, line in enumerate(lines):
            match = re.search(r"\bButton\b\s*(\([^)]*\))?\s*\{", line)
            if not match:
                continue
            depth, started, end = 0, False, index
            while end < len(lines) and end - index < 80:
                segment = lines[end][match.start():] if end == index else lines[end]
                for char in segment:
                    if char == "{":
                        depth, started = depth + 1, True
                    elif char == "}":
                        depth -= 1
                if started and depth <= 0:
                    break
                end += 1
            body = "\n".join(lines[index:end + 1])
            tail, cursor = [lines[end].split("}")[-1]] if end < len(lines) else [], end + 1
            while cursor < len(lines) and lines[cursor].strip().startswith(".") and cursor - end < 12:
                tail.append(lines[cursor])
                cursor += 1
            modifiers = "\n".join(tail)
            if label_style.search(body) and "buttonStyle" not in modifiers and "tint(" not in modifiers and "buttonStyle" not in body:
                problems.append(f"{rel}:{index + 1}: Button with .foregroundStyle(.primary/.secondary) and no buttonStyle: the text turns accent-colored (use Color.primary / Color.secondary)")


def check_financekit():
    """FinanceKit closes the app when it is called without Apple's authorization: the switch `ArdaneFinanceKit` of
    Config/App-Info.plist may be true only when the entitlement com.apple.developer.financekit is in the app's
    entitlements (see scripts/signing/README.md)."""
    info = plistlib.load(open(os.path.join(ROOT, "Config", "App-Info.plist"), "rb"))
    entitlements = plistlib.load(open(os.path.join(ROOT, "Config", "Ardane.entitlements"), "rb"))
    if info.get("ArdaneFinanceKit") is True and "com.apple.developer.financekit" not in entitlements:
        problems.append("Config/App-Info.plist: ArdaneFinanceKit is true without com.apple.developer.financekit in Config/Ardane.entitlements")


def check_wallpapers():
    """A wallpaper added or changed is looked at before it ships (2026-12-29: a leopard cut by the edge of the screen)."""
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import wallpapers_review
    todo = wallpapers_review.pending()
    if todo:
        problems.append(f"Wallpapers not reviewed since their last change: {', '.join(todo[:6])}"
                        f"{'…' if len(todo) > 6 else ''} (python3 scripts/wallpapers_review.py sheet planche.png, look, then approve)")


def warn_markdown_only_commit():
    """The workflow ignores pushes that change only .md files: a [daily] or [interne] commit made of notes alone
    starts nothing (2026-11-17: the [daily] of Finances, eb599e0). Warning only, never a failure (in the CI nothing
    is staged)."""
    import subprocess
    try:
        staged = subprocess.run(["git", "diff", "--cached", "--name-only"], cwd=ROOT, capture_output=True,
                                text=True, timeout=20).stdout.split()
    except (OSError, subprocess.SubprocessError):
        return
    if staged and all(name.lower().endswith(".md") for name in staged):
        print("WARNING: only .md files are staged: this commit will not start the CI (paths-ignore \"**.md\" in "
              ".github/workflows/build.yml), whatever its tag. Add the non-.md files it is meant to test.")


warn_markdown_only_commit()
checked = check_memberwise()
kinds = check_kinds()
check_release_safety()
check_button_label_tint()
check_internal_premium()
check_privacy_manifest()
check_financekit()
check_api_keys()
icons = check_app_icons()
check_wallpapers()
if problems:
    print("\n".join(problems))
    print(f"\n{len(problems)} problem(s)")
    sys.exit(1)
print(f"OK: {checked} memberwise calls checked, {kinds} widget kinds, {icons} app icons, Release safety, internal Premium build and privacy manifest verified")
