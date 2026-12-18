# AudioKeeper

A macOS menu bar utility that follows the system default audio output. It keeps an audio stream open alongside music and other apps. This may reduce idle buzzing or clipped sounds on some speakers. Results depend on Bluetooth encoding and speaker firmware.

## 安装与使用

从 [Releases](https://github.com/solstice621/AudioKeeper/releases/latest) 下载 ZIP，解压后将 AudioKeeper.app 放进个人应用程序目录 `~/Applications`，双击打开。需要 macOS 13 或更高版本。发布包为本地临时签名，未经 Apple 公证，系统可能拦截首次启动。也可以从源码构建。

点击菜单栏的圆形波形图标切换模式。默认纯静音，若仍有嗡声，可依次试用 −100 dBFS、−80 dBFS 两档循环噪声（峰值）。选择会自动保存，包括暂停。应用不会修改系统音量。

跟随系统默认音频输出，不读取设备名称，不限制品牌或类型。切换到耳机、内置扬声器、显示器或 USB 声卡时，所选模式会继续生效。每秒检查一次输出路由变化。切换设备可能有约一秒延迟。电脑睡眠期间保活会中断，唤醒后会重新检查。如果音频切换时系统音频组件卡住超过 5 秒，应用会自动重启自身以恢复保活。持续保活可能增加耗电，无法保证消除硬件噪声。

## Build and run

With Xcode Command Line Tools installed, run these commands from the repository root.

```sh
./build.sh
mkdir -p ~/Applications
ditto build/AudioKeeper.app ~/Applications/AudioKeeper.app
open ~/Applications/AudioKeeper.app
```

The universal build targets Apple Silicon and Intel. Tested on Apple Silicon only.

## Optional login startup

Quit the app before running `./login.sh enable` from this repository. It starts the installed copy immediately and on login, and requests a restart after an abnormal exit. A normal quit lasts until the next login. Run `./login.sh disable` to stop and remove the LaunchAgent before uninstalling. The ZIP alone does not install a background service.
