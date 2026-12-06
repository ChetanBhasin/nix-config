{
  fetchurl,
  lib,
  stdenvNoCC,
}:

stdenvNoCC.mkDerivation rec {
  pname = "octopus-cli";
  version = "2.31.2";

  src = fetchurl {
    url = "https://github.com/OctopusDeploy/cli/releases/download/v${version}/octopus_${version}_macOS_arm64.tar.gz";
    hash = "sha256-7hsK+Lkasd65vHRczhfNR4yb0vbuk9efK/17PIKKd7I=";
  };

  sourceRoot = ".";
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 octopus "$out/bin/octopus"
    runHook postInstall
  '';

  meta = {
    description = "Command-line client for Octopus Deploy";
    homepage = "https://github.com/OctopusDeploy/cli";
    license = lib.licenses.asl20;
    mainProgram = "octopus";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
