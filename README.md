# ClassicPod

A native Objective-C iPod Classic-style interface for jailbroken iPod touch devices.
The project targets iPhone OS 3.1.3 as its baseline and builds a fat armv6 +
armv7 application for 1G through 5G hardware.

## Layout

```
src/ClassicPod/
  App/        application entry point and navigation coordinator
  Platform/   device profiles and haptic/audio drivers
  Theme/      theme asset loading and typography/colors
  Media/      media library, playback engine and queue
  Support/    shared settings, feedback and helpers
  UI/         Wheel, StatusBar, SplitMenu, CoverFlow, NowPlaying
Resources/    themes, sounds and @2x assets
assets/svg/   source artwork for the asset pipeline
scripts/      build, packaging and asset generation
```

## Build

The iOS 3.1.3 SDK is required. By default the build script looks in
`work/sdk/iPhoneOS3.1.3.sdk`; override it with `IPC_SDK`.

```sh
make app                 # fat armv6 + armv7 app and dylib
make assets              # regenerate theme PNGs from assets/svg
make deb                 # package the built app
```

`IPC_ARCHS` can restrict the build, for example `IPC_ARCHS=armv6 make app`.

## Device support

`IPCDeviceProfile` maps `iPod1,1` through `iPod5,1` to screen scale, viewport,
deck geometry and Cover Flow cache limits. Theme images resolve `@2x` variants
manually because iOS 3.1.3 does not do so automatically. The 1G-4G 320x480
composition is the tested baseline; 5G already receives the taller viewport and
Retina assets, while a taller menu canvas remains a future layout addition.
