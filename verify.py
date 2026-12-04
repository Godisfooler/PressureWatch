#!/usr/bin/env python3
"""静态检查：Swift 源文件括号平衡 + 工程文件覆盖完整性。
在 Windows/Mac 均可运行：python3 verify.py
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
PAIRS = {'(': ')', '[': ']', '{': '}'}
CLOSE = {v: k for k, v in PAIRS.items()}


def strip_strings_and_comments(text):
    """粗略移除字符串字面量与注释，避免其中的括号干扰检查。"""
    out = []
    i = 0
    n = len(text)
    in_string = False
    in_line_comment = False
    in_block_comment = 0
    while i < n:
        c = text[i]
        if in_line_comment:
            if c == '\n':
                in_line_comment = False
                out.append(c)
            i += 1
            continue
        if in_block_comment:
            if c == '/' and i + 1 < n and text[i + 1] == '*':
                in_block_comment += 1
                i += 2
                continue
            if c == '*' and i + 1 < n and text[i + 1] == '/':
                in_block_comment -= 1
                i += 2
                continue
            i += 1
            continue
        if in_string:
            if c == '\\':
                i += 2
                continue
            if c == '"':
                in_string = False
            i += 1
            continue
        if c == '/' and i + 1 < n and text[i + 1] == '/':
            in_line_comment = True
            i += 2
            continue
        if c == '/' and i + 1 < n and text[i + 1] == '*':
            in_block_comment = 1
            i += 2
            continue
        if c == '"':
            in_string = True
            i += 1
            continue
        out.append(c)
        i += 1
    return ''.join(out)


def check_balance(path):
    with open(path, encoding='utf-8') as f:
        raw = f.read()
    code = strip_strings_and_comments(raw)
    stack = []
    for idx, ch in enumerate(code):
        if ch in PAIRS:
            stack.append((ch, idx))
        elif ch in CLOSE:
            if not stack:
                return f"多余的闭括号 '{ch}'"
            open_ch, open_idx = stack.pop()
            if PAIRS[open_ch] != ch:
                return f"括号不匹配：位置 {open_idx} 的 '{open_ch}' 与位置 {idx} 的 '{ch}'"
    if stack:
        ch, idx = stack[-1]
        return f"未闭合的 '{ch}'（位置 {idx}）"
    return None


def main():
    swift_files = []
    for dirpath, _, filenames in os.walk(ROOT):
        for name in filenames:
            if name.endswith('.swift'):
                swift_files.append(os.path.join(dirpath, name))

    print(f"找到 {len(swift_files)} 个 Swift 文件：")
    errors = []
    for path in sorted(swift_files):
        rel = os.path.relpath(path, ROOT)
        size = os.path.getsize(path)
        err = check_balance(path)
        status = "OK" if err is None else f"错误: {err}"
        print(f"  [{status:>4}] {rel} ({size} bytes)")
        if err:
            errors.append((rel, err))
        if size < 100:
            errors.append((rel, "文件过小，可能内容不完整"))

    # 检查工程配置覆盖
    yml_path = os.path.join(ROOT, 'project.yml')
    if not os.path.exists(yml_path):
        errors.append(('project.yml', '缺失'))
    else:
        with open(yml_path, encoding='utf-8') as f:
            yml = f.read()
        for folder in ['iOS', 'Shared', 'Watch', 'WatchWidget', 'iOSWidget']:
            if f"- {folder}" not in yml:
                errors.append(('project.yml', f'未包含源目录 {folder}'))

    # 检查 IPA 工程配置覆盖
    ipa_yml = os.path.join(ROOT, 'project-ipa.yml')
    if not os.path.exists(ipa_yml):
        errors.append(('project-ipa.yml', '缺失'))
    else:
        with open(ipa_yml, encoding='utf-8') as f:
            content = f.read()
        for folder in ['iOS', 'Shared']:
            if f"- {folder}" not in content:
                errors.append(('project-ipa.yml', f'未包含源目录 {folder}'))
        if 'INFOPLIST_FILE' not in content:
            errors.append(('project-ipa.yml', '未设置 INFOPLIST_FILE'))
        if 'CODE_SIGN_ENTITLEMENTS' not in content:
            errors.append(('project-ipa.yml', '未配置 HealthKit entitlements'))

    # 检查关键新文件存在（真实数据源 / 共享层 / 设置 / 洞察）
    required_files = [
        'Shared/Health/HealthKitStore.swift',
        'Shared/Data/SharedDataStore.swift',
        'Shared/Engine/InsightEngine.swift',
        'Shared/Models/HealthModels.swift',
        'iOS/Views/SettingsView.swift',
        'iOS/Views/DataExporter.swift',
        'iOS/Views/BreathingView.swift',
        'iOS/PressureWatch.entitlements',
        'iOS/PressureWatchIPA.entitlements',
        'iOSWidget/PressureIOSWidget.entitlements',
        'Watch/PressureWatchWatch.entitlements',
        'WatchWidget/PressureWatchWidget.entitlements',
    ]
    for rel in required_files:
        if not os.path.exists(os.path.join(ROOT, rel)):
            errors.append((rel, '缺失（真实数据/共享层关键文件）'))

    # 检查所有 entitlements 里的 App Group 一致
    group_id = 'group.com.example.pressurewatch'
    for ent in ['iOS/PressureWatch.entitlements', 'iOSWidget/PressureIOSWidget.entitlements',
                'Watch/PressureWatchWatch.entitlements', 'WatchWidget/PressureWatchWidget.entitlements']:
        p = os.path.join(ROOT, ent)
        if os.path.exists(p):
            with open(p, encoding='utf-8') as f:
                if group_id not in f.read():
                    errors.append((ent, f'未声明 App Group {group_id}'))

    print()
    if errors:
        print(f"发现 {len(errors)} 个问题：")
        for rel, err in errors:
            print(f"  - {rel}: {err}")
        sys.exit(1)
    print("全部检查通过。")
    return 0


if __name__ == '__main__':
    sys.exit(main())
