# GABRIEL for Android

[GABRIEL](https://github.com/BFG508/GABRIEL) is a flight simulator by BFG508
with 21 aircraft and 75 missions. It’s written in C with raylib.

This project turns the original game into a signed **Android 10+ APK** with
`zig build`. The game code stays unchanged. You can build it without
installing Gradle, a JDK, the Android SDK or the NDK.

![GABRIEL’s autopilot lands on a carrier using the on-screen stick and throttle](https://raw.githubusercontent.com/ForgeAndroid/GABRIEL/95e42752dc34f18ef99e65c760b253482b328f9e/brand/screenshots/autopilot-touch.gif)

## Build and run

On **x86_64 Linux**, use **Zig 0.17.1** and **fasmg**. If you have **fasm**
instead, the build uses it to assemble fasmg for you.

```sh
git clone https://github.com/ForgeAndroid/gabriel-android.git
cd gabriel-android
zig build
```

Install **`zig-out/gabriel.apk`** on an ARM64 phone, or connect it over
ADB and run `zig build android-run`. For an x86_64 emulator, use
`zig build -Dabi=x86_64 -p zig-out/emulator`.

<details>
<summary>Linux tools, first build and signing keys</summary>

Install Git, tar, zip, unzip, POSIX sh, awk, coreutils and flock.
Some fasm packages require 32-bit executable support.

The first build downloads the pinned sources from GitHub and generates a
debug key in `.keys/debug/`. Keep the key private and reuse it for updates.
The app ID is `dev.forgeandroid.gabriel`, so the official game and this
build keep separate saves.

</details>

## How the APK comes together

1. **Get the game.** [build.zig.zon](build.zig.zon) pins the
   [ForgeAndroid fork of GABRIEL 2.1.0](https://github.com/ForgeAndroid/GABRIEL/tree/95e42752dc34f18ef99e65c760b253482b328f9e).
   Zig checks the local game files against the pinned package hash.
   The build picks up all 49 C files in `src/` and `android/` automatically.
2. **Build one shared library.** [build.zig](build.zig) compiles the game
   and [raylib 5.5](https://github.com/raysan5/raylib/tree/5.5) into
   `libgabriel.so` using Android headers, startup code and linker stubs
   from [zig-bionic](https://github.com/ForgeAndroid/zig-bionic).
   Android loads the library through `NativeActivity`.
3. **Package and sign.** [ForgeDex](https://github.com/ForgeAndroid/forgedex)
   assembles the [manifest](android/manifest.asm) and [resources](android/resources.asm).
   [package.sh](tools/package.sh) bundles the library, icon and licenses,
   then signs the APK with [apksign](https://github.com/ForgeAndroid/apksign).

### Why raylib is built this way

This started as an experiment to see whether Zig could build an existing
raylib game for Android without changing its C code. GABRIEL already
includes `rcore.c` in `android/native.c` and `raudio.c` in `android/sound.c`,
so this build compiles only the remaining raylib modules separately.

For a new game, I’d build raylib as a library and link it directly from
`build.zig`. That keeps raylib’s implementation files out of the game code.

<details>
<summary>Build targets and tests</summary>

| Command | What it does |
| --- | --- |
| `zig build native` | Build just the Android shared library. |
| `zig build check-sources` | Verify the local game package against the hash in `build.zig.zon`. |
| `zig build check-apk` | Check the archive, ABI, 16 KiB alignment, imports and NativeActivity entry point. |
| `zig build test` | Run 25 unit test groups and simulate all 75 missions with each allowed aircraft. |

APK checks use `cmp` and `readelf`, plus `apksigner` and `zipalign` if installed.
Host tests need Linux raylib 5.5. To use a static library, run
`zig build test -Draylib-lib=/path/to/libraylib.a`.

</details>

## Credits and licenses

[GABRIEL and the flight demo](https://github.com/BFG508/GABRIEL/tree/95e42752dc34f18ef99e65c760b253482b328f9e)
by BFG508 · [Game MIT license](https://github.com/ForgeAndroid/GABRIEL/blob/95e42752dc34f18ef99e65c760b253482b328f9e/LICENSE) ·
[Wrapper MIT license](LICENSE) · [Third-party notices](NOTICE)
