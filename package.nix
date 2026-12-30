{
  lib,
  stdenvNoCC,
  versionCheckHook,
  darwin,
  bun,
  nodejs,
  pnpm,
  pnpmConfigHook,
  fetchPnpmDeps,
}:
let
  packageJson = lib.importJSON ./package.json;

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./package.json
      ./pnpm-lock.yaml
      ./src
    ];
  };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = packageJson.name;
  inherit (packageJson) version;
  inherit src;

  nativeBuildInputs = [
    bun
    nodejs
    pnpm
    pnpmConfigHook
  ]
  ++ lib.optional stdenvNoCC.hostPlatform.isDarwin darwin.autoSignDarwinBinariesHook;
  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname src;
    fetcherVersion = 4;
    hash = "sha256-Az+LzGmWnNA6+W/JwnxHh2zZmj+fTUrKVt5pVln7TFA=";
  };
  buildPhase = ''
    runHook preBuild
    bun run build
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 askl "$out/bin/askl"
    runHook postInstall
  '';
  versionCheckProgramArg = "--version";
  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  meta = {
    inherit (packageJson) description homepage;
    license = lib.getLicenseFromSpdxId packageJson.license;
    mainProgram = builtins.head (builtins.attrNames packageJson.bin);
    platforms = import ./nix/systems.nix;
  };
})
