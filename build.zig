const std = @import("std");
const Build = std.Build;
const Path = Build.LazyPath;
const Abi = enum { arm64, x86_64 };
const sdk = "29";
const name = "gabriel";
const package = "dev.forgeandroid.gabriel";

pub fn build(b: *Build) !void {
    const abi = b.option(Abi, "abi", "Android CPU (default arm64)") orelse .arm64;
    const optimize = b.option(std.builtin.Optimize, "optimize", "Android build mode") orelse .small;
    const ray = source(b, "raysan5/raylib", "c1ab645ca298a2801097931d1079b10ff7eb9df8");
    const game = b.dependency("gabriel", .{});
    const bionic = b.dependency("bionic", .{}).path(".");
    const lib = try androidLibrary(b, game, ray.path(b, "src"), bionic, abi, optimize);
    b.step("native", "Build just the Android .so").dependOn(&b.addInstallArtifact(lib, .{}).step);
    const apk = packageApk(b, lib, game.path("."), ray, bionic, abi);
    const copy = b.addInstallFile(apk, name ++ ".apk");
    b.getInstallStep().dependOn(&copy.step);
    b.step("apk", "Assemble and sign the APK").dependOn(&copy.step);

    // Recheck the local game tree against the same pin used by Zig on download.
    const sources = Build.Step.Run.create(b, "Verify GABRIEL package hash");
    sources.addFileArg(.zig_exe);
    sources.addArg("fetch");
    sources.addDirectoryArg(game.path("."));
    sources.has_side_effects = true; // Changes inside a directory argument do not invalidate the run cache.
    sources.expectStdOutEqual(b.fmt("{s}\n", .{game.builder.pkg_hash}));
    lib.step.dependOn(&sources.step);
    b.step("check-sources", "Verify the pinned GABRIEL package").dependOn(&sources.step);

    const verify = b.addSystemCommand(&.{ "sh", "tools/check-apk.sh" });
    verify.addFileArg(apk);
    b.step("check-apk", "Check APK contents, ELF dependencies and entry point").dependOn(&verify.step);

    const install = b.addSystemCommand(&.{ "adb", "install", "-r" });
    install.addFileArg(apk);
    const launch = b.addSystemCommand(&.{ "adb", "shell", "am", "start", "-n", package ++ "/android.app.NativeActivity" });
    launch.step.dependOn(&install.step);
    b.step("android-run", "Install and launch through adb").dependOn(&launch.step);

    try hostTests(b, game, ray.path(b, "src"), &sources.step);
}

// raylib 5.5 has a manifest for an older Zig version. Fetch its source with Git.
fn source(b: *Build, repo: []const u8, rev: []const u8) Path {
    const fetch = b.addSystemCommand(&.{
        "sh",     "-c",
        \\set -eu
        \\repo=$1
        \\rev=$2
        \\dest=$3
        \\tmp=$(mktemp -d)
        \\trap 'rm -rf "$tmp"' EXIT
        \\git init -q "$tmp"
        \\git -C "$tmp" fetch -q --depth=1 "https://github.com/$repo.git" "$rev"
        \\test "$(git -C "$tmp" rev-parse FETCH_HEAD)" = "$rev"
        \\git -C "$tmp" archive --format=tar "$rev" > "$tmp/source.tar"
        \\mkdir -p "$dest"
        \\tar -xf "$tmp/source.tar" -C "$dest"
        ,
        "source", repo,
        rev,
    });
    return fetch.addOutputDirectoryArg2("source", .{});
}

fn sourceLessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

fn addGameSources(b: *Build, mod: *Build.Module, game: *Build.Dependency, ray: Path, android: bool) !void {
    const common = [_][]const u8{ "-std=gnu99", "-DGAME_VERSION=2.1.0", "-fno-strict-aliasing" };
    const flags: []const []const u8 = if (android)
        &(common ++ android_flags)
    else
        &(common ++ [_][]const u8{"-DPLATFORM_DESKTOP"});
    mod.addIncludePath(game.path("include"));
    mod.addSystemIncludePath(ray);
    var files: std.ArrayList([]const u8) = .empty;
    const io = b.graph.io;
    for ([_][]const u8{ "src", "android" }) |folder| {
        if (!android and std.mem.eql(u8, folder, "android")) continue;
        b.dependOnDirectoryContents(game.path(folder));
        var dir = try game.builder.root.openDir(io, folder, .{ .iterate = true });
        defer dir.close(io);
        var it = dir.iterate();
        while (try it.next(io)) |entry| {
            if (entry.kind != .file or !std.mem.endsWith(u8, entry.name, ".c")) continue;
            if (!android and std.mem.eql(u8, entry.name, "main.c")) continue;
            try files.append(b.allocator, b.pathJoin(&.{ folder, entry.name }));
        }
    }
    std.mem.sort([]const u8, files.items, {}, sourceLessThan);
    mod.addCSourceFiles(.{ .root = game.path("."), .files = files.items, .flags = flags });
}

fn hostTests(b: *Build, game: *Build.Dependency, ray: Path, verify_sources: *Build.Step) !void {
    const mod = b.createModule(.{ .target = b.graph.host, .optimize = .fast, .link_libc = true });
    try addGameSources(b, mod, game, ray, false);
    mod.addCSourceFile(.{ .file = game.path("tests/tests.c"), .flags = &.{ "-std=gnu99", "-DPLATFORM_DESKTOP", "-DGAME_VERSION=2.1.0" } });
    if (b.option([]const u8, "raylib-lib", "Path to a host raylib 5.5 static library for tests")) |path| {
        mod.addObjectFile(.{ .cwd_relative = path });
    } else mod.linkSystemLibrary("raylib", .{});
    for ([_][]const u8{ "dl", "m", "pthread", "rt" }) |sys|
        mod.linkSystemLibrary(sys, .{ .use_pkg_config = .no });
    const runner = b.addExecutable(.{ .name = "flight-tests", .root_module = mod });
    runner.step.dependOn(verify_sources);
    const test_step = b.step("test", "Run upstream unit groups and all missions on Linux with raylib 5.5");
    // Run the unit suite and the six upstream mission partitions with isolated saves.
    const parts = 6;
    for (0..parts + 1) |part| {
        const run = b.addRunArtifact(runner);
        run.setCwd(b.tmpPath());
        run.expectExitCode(0);
        run.step.name = if (part == 0) "Unit tests" else b.fmt("Missions {d}/{d}", .{ part, parts });
        run.setEnvironmentVariable("XDG_DATA_HOME", ".");
        if (part != 0) run.addArgs(&.{ "part", b.fmt("{d}", .{part}), b.fmt("{d}", .{parts}) });
        test_step.dependOn(&run.step);
    }
}

const android_flags = [_][]const u8{
    "-DPLATFORM_ANDROID",  "-DGRAPHICS_API_OPENGL_ES2", "-DSUPPORT_CUSTOM_FRAME_CONTROL", "-DNDEBUG",
    "-fvisibility=hidden", "-ffunction-sections",       "-fdata-sections",
};

fn androidLibrary(b: *Build, game: *Build.Dependency, ray: Path, bionic: Path, abi: Abi, optimize: std.builtin.Optimize) !*Build.Step.Compile {
    const arch: std.Target.Cpu.Arch = if (abi == .arm64) .aarch64 else .x86_64;
    const target = b.resolveTargetQuery(.{
        .cpu_arch = arch,
        .os_tag = .linux,
        .abi = .android,
        .android_api_level = std.fmt.parseInt(u32, sdk, 10) catch unreachable,
    });
    const mod = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true });
    const lib = b.addLibrary(.{ .name = name, .linkage = .dynamic, .root_module = mod });
    lib.link_z_defs = true;
    lib.link_z_max_page_size = 16384;

    const profile = b.addSystemCommand(&.{"sh"});
    profile.addFileArg(bionic.path(b, "profile.sh"));
    profile.addArgs(&.{ @tagName(arch), sdk });
    mod.addLibraryPath(profile.addOutputDirectoryArg2("stubs", .{}));
    profile.addFileArg2(.zig_exe, .{ .make_absolute = true });
    profile.has_side_effects = true;
    lib.setLibCFile(profile.captureStdOut(.{}));

    mod.addSystemIncludePath(b.path("android/glue"));
    try addGameSources(b, mod, game, ray, true);
    // GABRIEL's native.c includes the glue and rcore.c. Its sound.c
    // includes raudio.c. Only these other raylib units compile separately.
    mod.addCSourceFiles(.{
        .root = ray,
        .files = &.{ "rshapes.c", "rtextures.c", "rtext.c", "rmodels.c", "utils.c" },
        .flags = &android_flags,
    });
    for ([_][]const u8{ "android", "log", "EGL", "GLESv2", "OpenSLES", "dl", "m" }) |sys|
        mod.linkSystemLibrary(sys, .{ .use_pkg_config = .no });
    return lib;
}

fn packageApk(b: *Build, lib: *Build.Step.Compile, game: Path, ray: Path, bionic: Path, abi: Abi) Path {
    const dex = b.dependency("forgedex", .{}).path(".");
    const sign = b.dependency("apksign", .{}).path(".");
    const signer = b.addExecutable(.{ .name = "apksign", .root_module = b.createModule(.{
        .root_source_file = sign.path(b, "src/main.zig"),
        .target = b.graph.host,
        .optimize = .safe,
    }) });
    const pack = b.addSystemCommand(&.{ "sh", "tools/package.sh" });
    if (b.findProgram(.{ .names = &.{"fasmg"} })) |asm_path| {
        pack.addArg(asm_path);
    } else {
        const src = b.dependency("fasmg", .{}).path(".");
        const fasm = b.findProgramLazy(.{ .names = &.{"fasm"} });
        const assemble = Build.Step.Run.create(b, "Bootstrap fasmg from source");
        assemble.addFileArg(fasm);
        assemble.addArgs(&.{ "-m", "65536" });
        assemble.addFileArg(src.path(b, "core/source/linux/x64/fasmg.asm"));
        const exe = assemble.addOutputFileArg("fasmg");
        const chmod = b.addSystemCommand(&.{ "chmod", "+x" });
        chmod.addFileArg(exe);
        pack.step.dependOn(&chmod.step);
        pack.addFileArg(exe);
    }
    pack.addDirectoryArg(dex);
    pack.addDirectoryArg(bionic);
    pack.addArtifactArg(signer);
    pack.addArtifactArg(lib);
    pack.addArgs(&.{ if (abi == .arm64) "arm64-v8a" else "x86_64", sdk, package, name });
    pack.has_side_effects = true;
    const apk = pack.addOutputFileArg(name ++ ".apk");
    for ([_]Path{ game, ray }) |tree| pack.addDirectoryArg(tree);
    return apk;
}
