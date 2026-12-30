# 选编译用的开发包。装好并选中 Xcode 时用它自带的;只有命令行工具时用 26.5:
# 27 的开发包需要 Xcode 里的一个部件,命令行工具没有。
if [[ -z "${SDKROOT:-}" && "$(xcode-select -p)" == */CommandLineTools ]]; then
  export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi
