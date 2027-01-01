                                                                     OrbitVM
OrbitVM is a fork of UTM focusing on changing the UI.
It won't have a signed ipa and won't be available on the app store since I don't have a paid apple account so you need to sign it yourself with an apple ID signer or an enterprise certificate signer.
There are 2 versions. OrbitVM SE and OrbitVM JIT
OrbitVM SE (Threaded Tiny Code Interpreter) doesn't need a JIT enabler. TCTI executes pre-compiled instruction chains. Meaning, instead of translating it at full speed, it translates the code slower and safer by translating it in safe pre-made blocks of code for the iPhone to execute. However, it is way slower than JIT (5-10x slower). I don't recommend using this version with modern operating systems such as Windows 7-11, or other heavy Linux distros such as Ubuntu, Fedora, Red Hat, etc. Use this version only for retro operating systems such as retro windows and older Linux distros or more lightweight versions with lightweight desktop environments.

JIT (Just in time) works by translating the code at full speed making the user experience more pleasant. Though it is still emulation so it will not be blazing fast. This version requires a JIT enabler such as StikDebug, SideJIT, AltJIT or StosDebug. 
There is currently no HV version that allows users to translate it at near native speeds (for people on the iPhone 14 pro/pro max on iOS 16.0 - 16.3.1 or for people on M1/M2 iPad. For HV to work you need to be on iPadOS 14.0 - 16.3.1 jailbroken or with Trollstore installed).



























#  UTM
[![Build](https://github.com/utmapp/UTM/actions/workflows/build.yml/badge.svg?branch=main&event=push)][1]
[![Mac App Store](https://img.shields.io/badge/Mac_App_Store-UTM-0D96F6?logo=appstore&logoColor=white)](https://apps.apple.com/us/app/utm-virtual-machines/id1538878817)
[![App Store](https://img.shields.io/badge/App_Store-UTM_SE-0D96F6?logo=appstore&logoColor=white)](https://apps.apple.com/us/app/utm-se-retro-pc-emulator/id1564628856)
[![Download](https://img.shields.io/badge/Download-UTM.dmg-24292F?logo=github&logoColor=white)](https://github.com/utmapp/UTM/releases/latest/download/UTM.dmg)

> It is possible to invent a single machine which can be used to compute any computable sequence.

-- <cite>Alan Turing, 1936</cite>

UTM is a full featured system emulator and virtual machine host for iOS, macOS, and visionOS. It is based off of QEMU. In short, it allows you to run Windows, Linux, and more on your Mac, iPhone, and iPad. More information at https://getutm.app/ and https://mac.getutm.app/

<p align="center">
  <img width="450px" alt="UTM running on an iPhone" src="screen.png">
  <br>
  <img width="450px" alt="UTM running on a MacBook" src="screenmac.png">
</p>

## Features

* Full system emulation (MMU, devices, etc) using QEMU
* 30+ processors supported including x86_64, ARM64, and RISC-V
* VGA graphics mode using SPICE and QXL
* Text terminal mode
* USB devices
* JIT based acceleration using QEMU TCG
* Frontend designed from scratch for macOS 12+ and iOS 15+ using the latest and greatest APIs
* Create, manage, run VMs directly from your device

## Additional macOS Features

* Hardware accelerated virtualization using Hypervisor.framework and QEMU
* Boot macOS guests with Virtualization.framework

## UTM SE

UTM/QEMU requires dynamic code generation (JIT) for maximum performance. JIT on iOS devices require either a jailbroken device, or one of the various workarounds found for specific versions of iOS (see "Install" for more details).

UTM SE ("slow edition") uses a [threaded interpreter][3] which performs better than a traditional interpreter but still slower than JIT. This technique is similar to what [iSH][4] does for dynamic execution. As a result, UTM SE does not require jailbreaking or any JIT workarounds and can be sideloaded as a regular app.

To optimize for size and build times, only the following architectures are included in UTM SE: ARM, PPC, RISC-V, and x86 (all with both 32-bit and 64-bit variants).

## Install

UTM (SE) for iOS: https://docs.getutm.app/installation/ios/

UTM is also available for macOS: https://docs.getutm.app/installation/macos/

## OrbitVM iOS builds

The GitHub Actions **OrbitVM iOS IPAs** workflow produces separate unsigned `OrbitVM-JIT.ipa` and `OrbitVM-SE.ipa` artifacts on pushes to `main` and manual runs. Download them from the completed workflow run's Artifacts section, then sign with your Apple ID or certificate before installing on a stock device. TCI does not need JIT; the JIT build needs a supported JIT launch method.

## Development

### [macOS Development](Documentation/MacDevelopment.md)

### [iOS Development](Documentation/iOSDevelopment.md)

## Related

* [iSH][4]: emulates a usermode Linux terminal interface for running x86 Linux applications on iOS
* [a-shell][5]: packages common Unix commands and utilities built natively for iOS and accessible through a terminal interface

## License

UTM is distributed under the permissive Apache 2.0 license. However, it uses several (L)GPL components. Most are dynamically linked but the gstreamer plugins are statically linked and parts of the code are taken from qemu. Please be aware of this if you intend on redistributing this application.

Some icons made by [Freepik](https://www.freepik.com) from [www.flaticon.com](https://www.flaticon.com/).

Additionally, UTM frontend depends on the following MIT/BSD License components:

* [IQKeyboardManager](https://github.com/hackiftekhar/IQKeyboardManager)
* [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)
* [ZIP Foundation](https://github.com/weichsel/ZIPFoundation)
* [InAppSettingsKit](https://github.com/futuretap/InAppSettingsKit)

Continuous integration hosting is provided by [MacStadium](https://macstadium.com/company/opensource)

[<img src="https://uploads-ssl.webflow.com/5ac3c046c82724970fc60918/5c019d917bba312af7553b49_MacStadium-developerlogo.png" alt="MacStadium logo" width="250">](https://www.macstadium.com)

  [1]: https://github.com/utmapp/UTM/actions?query=event%3Arelease+workflow%3ABuild
  [2]: screen.png
  [3]: https://github.com/ktemkin/qemu/blob/with_tcti/tcg/aarch64-tcti/README.md
  [4]: https://github.com/ish-app/ish
  [5]: https://github.com/holzschu/a-shell
