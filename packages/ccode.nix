{
  lib,
  bash,
  stdenv,
  claude-code ? null,
  writeTextFile,
  defaultProfile ? "default",
  claudeBin ? if stdenv.hostPlatform.isDarwin then "claude" else "${claude-code}/bin/claude",
}:

# ccode - profile proxy for claude-code.
#
# On Linux, the script invokes claude by Nix store path, keeping claude-code
# alive as a content reference of the built output. On Darwin, claude is
# installed via Homebrew (claude-code@latest cask), so ccode resolves it at
# runtime via PATH with a Homebrew fallback.

let
  script =
    lib.replaceStrings
      [
        "@DEFAULT_PROFILE@"
        "@CLAUDE_BIN@"
      ]
      [
        defaultProfile
        claudeBin
      ]
      (builtins.readFile ./ccode.sh);
in
writeTextFile {
  name = "ccode-0.1.0";
  destination = "/bin/ccode";
  executable = true;
  text = ''
    #!${bash}/bin/bash

    ${script}
  '';
  checkPhase = ''
    ${bash}/bin/bash -n "$target"
  '';
  meta = with lib; {
    description = "Profile proxy for claude-code: per-profile CLAUDE_CONFIG_DIR under ~/.ccode/profiles";
    license = licenses.mit;
    mainProgram = "ccode";
    platforms = platforms.all;
  };
}
