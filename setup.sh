#!/bin/bash
# 一键生成 PressureWatch.xcodeproj 并打开。
# 用法：在 Mac 终端执行  bash setup.sh
set -e

cd "$(dirname "$0")"

echo "==> 检查 XcodeGen..."
if ! command -v xcodegen &> /dev/null; then
  echo "未安装 XcodeGen，正在通过 Homebrew 安装..."
  if command -v brew &> /dev/null; then
    brew install xcodegen
  else
    echo "未找到 Homebrew。请先安装 XcodeGen："
    echo "  https://github.com/yonaskolb/XcodeGen#installation"
    echo "安装后重新运行本脚本。"
    exit 1
  fi
fi

echo "==> 生成 Xcode 工程..."
xcodegen generate

echo "==> 完成。正在打开工程..."
open PressureWatch.xcodeproj

echo ""
echo "下一步："
echo "  1. 在 Xcode 中选择 PressureWatch scheme，连接 iPhone 模拟器运行"
echo "  2. 选择 PressureWatchWatch scheme 运行 Watch App"
echo "  3. 表盘小组件：长按表盘 → 编辑 → 添加 PressureWatch 复杂功能"
