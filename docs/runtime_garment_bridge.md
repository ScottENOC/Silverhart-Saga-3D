# Runtime Ara garment generation

The live garment path uses the existing TypeScript builders in `tools/ara_native`.
Godot extracts the actual wearer's Ara anatomy and Skin binding, the in-process
GodotJS runtime calls those builders, and the returned geometry/weights are
attached to that wearer's live `Skeleton3D`.

## Windows development setup

1. Initialise the pinned GodotJS source submodule:

   ```powershell
   git submodule update --init --recursive
   ```

2. Open the latest successful **GodotJS QuickJS-NG compatibility proof** workflow
   on GitHub and download its `godotjs-ext-quickjs-ng-windows-x86_64` artifact.

3. Install the three Windows editor/debug/release binaries into the game project:

   ```powershell
   pwsh -ExecutionPolicy Bypass -File tools/ci/install_godotjs_runtime.ps1 -ArchivePath "C:\Downloads\godotjs-ext-quickjs-ng-windows-x86_64.zip"
   ```

4. Build the self-contained TypeScript bundle. This is a developer/build-time
   step; the running game does not launch Node, pnpm or Blender:

   ```powershell
   pnpm --dir tools/ara_native install --no-frozen-lockfile
   pnpm --dir tools/ara_native build:godot-runtime
   ```

5. Open the Godot project. The extension is registered in `project.godot`.

The generated `scripts/garments/ara_garment_generator_runtime.js` is intentionally
ignored by Git and must be regenerated after changing the TypeScript garment
builder or its runtime facade. Game export/build automation must run the bundle
step before exporting.

## Validation

The GodotJS compatibility workflow now builds the extension, bundles the
existing Ara generator (including its PNG texture dependency), imports the main
Silverhart project, then runs `tests/test_runtime_garment_bridge.gd`. That test
generates a bikini top on the live player body and a skirt on Wren, and checks
that the resulting meshes carry valid four-influence skin weights and reference
the actual wearer's Skin and Skeleton3D.

This integration remains behind the existing equipment path until that proof
passes and the in-game visuals are reviewed. The old fitted-GLB path is not a
fallback for the new generator.

## Third-party licensing

GodotJS-Ext is LGPL-2.1. The pinned source and its license are retained under
`third_party/GodotJS-Ext` and `third_party/licenses`. Any distributed game
build must preserve the required notices and provide the corresponding
relinking/modification rights and materials under the LGPL terms. This is a
technical integration note, not a legal opinion; distribution packaging still
needs a deliberate licence-compliance review.

## iOS export and sideloading

The extension manifest includes an iOS release entry. The
**GodotJS QuickJS-NG compatibility proof** workflow has a separate macOS job
that builds both the iPhone-device and Apple-silicon simulator slices and
packages them as an XCFramework artifact. Download the artifact named
`godotjs-ext-quickjs-ng-ios-arm64` from a successful workflow run.

On a Mac with Xcode installed, install the downloaded artifact into the project:

```sh
bash tools/ci/install_godotjs_ios_runtime.sh ~/Downloads/godotjs-ext-quickjs-ng-ios-arm64.zip
```

Then export the Godot project for iOS and complete the Xcode build/signing
steps. Godot's iOS exporter requires macOS and Xcode; a Windows-only machine
cannot produce the final signed IPA. The native extension is platform-specific,
but the TypeScript garment generator and its generated runtime bundle remain
the same source across Windows and iOS.

A future automated IPA workflow can run on a macOS CI runner, but it will need
the Apple signing certificate and provisioning profile supplied as protected
CI secrets. The iOS XCFramework build alone does not sign or produce an IPA.
