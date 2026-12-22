{
  lib,
  pkgs,
  # Which `t3` the non-desktop commands drive. Defaults to the nixpkgs build with
  # the full provider toolchain, which is what a desktop wants. A headless host
  # passes `cli.nix` instead, to avoid a 3.2 GB Electron closure for a CLI.
  cli ? null,
  channel ? "nightly",
  # Whether "open in editor" gets VS Code, a 1 GB closure.
  vscode ? true,
}: let
  cloudflared = pkgs.callPackage ./cloudflared.nix {};

  t3codeNpm = pkgs.writeShellApplication {
    name = "npm";
    runtimeInputs = [pkgs.nodejs];
    text = ''
      prefix="''${XDG_DATA_HOME:-$HOME/.local/share}/t3code/npm"
      mkdir -p "$prefix/bin" "$prefix/lib"
      export npm_config_prefix="$prefix"
      exec npm "$@"
    '';
  };

  t3codeCodex = pkgs.writeShellApplication {
    name = "codex";
    text = ''
      user_codex="''${XDG_DATA_HOME:-$HOME/.local/share}/t3code/npm/bin/codex"
      if [[ -x "$user_codex" ]]; then
        exec "$user_codex" "$@"
      fi

      exec ${lib.getExe pkgs.codex} "$@"
    '';
  };

  # T3 runs `claude update` on whatever `claude` it resolves. On the Nix build
  # that installs a native copy into ~/.local/bin, which a systemd unit's PATH
  # never sees, so T3 kept probing the store version and reported "still
  # outdated". Prefer the native copy once it exists; the Nix build is only the
  # bootstrap that the first update replaces.
  t3codeClaude = pkgs.writeShellApplication {
    name = "claude";
    text = ''
      # Opus 5.6 runs without the global ~/.claude/CLAUDE.md. Claude Code has no
      # per-model switch for it and only honours the last --settings, so the
      # exclude is merged into the one T3 already passes.
      model=""
      settings="{}"
      original=("$@")
      args=()
      while (($# > 0)); do
        case "$1" in
          --)
            args+=("$@")
            break
            ;;
          --model=*) model="''${1#*=}" ;;
          --model) model="''${2-}" ;;
          --settings=*)
            settings="''${1#*=}"
            shift
            continue
            ;;
          --settings)
            settings="''${2-}"
            shift "$(($# > 1 ? 2 : 1))"
            continue
            ;;
        esac
        args+=("$1")
        shift
      done
      set -- "''${original[@]}"

      if [[ "$model" == claude-opus-5-6* ]]; then
        if [[ "$settings" != "{"* ]]; then
          settings="$(<"$settings")"
        fi
        settings="$(${lib.getExe pkgs.jq} --compact-output --arg file "$HOME/.claude/CLAUDE.md" \
          '.claudeMdExcludes += [$file]' <<<"$settings")"
        set -- --settings "$settings" "''${args[@]}"
      fi

      native_claude="$HOME/.local/bin/claude"
      if [[ -x "$native_claude" ]]; then
        exec "$native_claude" "$@"
      fi

      exec ${lib.getExe pkgs.claude-code} "$@"
    '';
  };

  opencodeProxy = pkgs.writeText "opencode-proxy.js" (builtins.readFile ./opencode-proxy.js);

  t3codeOpencode = pkgs.writeShellApplication {
    name = "opencode";
    runtimeInputs = [pkgs.nodejs];
    text = ''
      real_bin="${lib.getExe pkgs.opencode}"
      user_opencode="''${XDG_DATA_HOME:-$HOME/.local/share}/t3code/npm/bin/opencode"
      if [[ -x "$user_opencode" ]]; then
        real_bin="$user_opencode"
      fi

      # Upstream `opencode upgrade` asks an interactive "Install anyways?"
      # question on a package-manager-managed copy and waits for a keypress a
      # headless provider never sends, so T3's env update "times out" and never
      # touches anything. Do what T3 assumes happened instead: put the newest
      # release into that npm prefix, which this wrapper already prefers.
      for arg in "$@"; do
        if [[ "$arg" == "upgrade" ]]; then
          pkg_name="opencode-ai"
          if "$real_bin" --version 2>/dev/null | grep -Eq '(^|[^0-9])[2-9]\.[0-9]+\.[0-9]+'; then
            pkg_name="@opencode/cli"
          fi
          if "${lib.getExe t3codeNpm}" install --global "$pkg_name"; then
            if [[ -x "$user_opencode" ]]; then
              real_bin="$user_opencode"
            fi
            "$real_bin" --version || true
            exit 0
          fi
          echo "opencode upgrade failed" >&2
          exit 1
        fi
      done

      export REAL_OPENCODE_BIN="$real_bin"
      exec ${lib.getExe pkgs.nodejs} "${opencodeProxy}" "$@"
    '';
  };

  # In environments with PR_SET_NO_NEW_PRIVS (like the bubblewrap FHS sandbox
  # used by appimage-run), setuid binaries like sudo cannot elevate privileges.
  # When detected, escape the sandbox by running sudo on the host via systemd-run.
  t3codeSudo = pkgs.writeShellApplication {
    name = "sudo";
    text = ''
      if grep -q 'NoNewPrivs:[[:space:]]*1' /proc/self/status 2>/dev/null; then
        if [[ -t 0 && -t 1 ]]; then
          exec ${lib.getExe' pkgs.systemd "systemd-run"} --user --quiet --pty --same-dir --collect /run/wrappers/bin/sudo "$@"
        else
          exec ${lib.getExe' pkgs.systemd "systemd-run"} --user --quiet --pipe --same-dir --collect /run/wrappers/bin/sudo "$@"
        fi
      else
        exec /run/wrappers/bin/sudo "$@"
      fi
    '';
  };

  # When VS Code is opened from within T3 Code, launch it on the host via
  # systemd-run so it does not inherit T3 Code's bubblewrap container or
  # PR_SET_NO_NEW_PRIVS.
  t3codeEditor = pkgs.writeShellApplication {
    name = "code";
    text = ''
      if grep -q 'NoNewPrivs:[[:space:]]*1' /proc/self/status 2>/dev/null; then
        args=()
        for arg in "$@"; do
          if [[ "$arg" == "--wait" || "$arg" == "-w" ]]; then
            args+=("--wait" "--pipe")
            break
          fi
        done
        exec ${lib.getExe' pkgs.systemd "systemd-run"} --user --quiet --collect \
          --same-dir \
          --slice=app.slice \
          --description="VS Code" \
          "''${args[@]}" \
          ${lib.getExe pkgs.vscode} "$@"
      else
        exec ${lib.getExe pkgs.vscode} "$@"
      fi
    '';
  };

  # Present Codex and OpenCode as npm-managed providers to T3 Code while
  # keeping the mutable npm installation isolated from the declarative system
  # profile. T3 only offers `claude update` when the resolved path contains
  # /claude/versions/, so the Claude wrapper is copied there, not linked.
  t3codeProviderTools = pkgs.runCommand "t3code-provider-tools" {} ''
    mkdir -p "$out/bin" "$out/lib/node_modules/.bin" "$out/claude/versions"
    cp ${lib.getExe t3codeClaude} "$out/claude/versions/claude"
    ln -s "$out/claude/versions/claude" "$out/bin/claude"
    ln -s ${lib.getExe t3codeNpm} "$out/bin/npm"
    ln -s ${lib.getExe t3codeSudo} "$out/bin/sudo"
    ${lib.optionalString vscode ''ln -s ${lib.getExe t3codeEditor} "$out/bin/code"''}
    ln -s ${lib.getExe t3codeCodex} "$out/lib/node_modules/.bin/codex"
    ln -s ${lib.getExe t3codeOpencode} "$out/lib/node_modules/.bin/opencode"
  '';

  providerPath = "${t3codeProviderTools}/lib/node_modules/.bin:${lib.makeBinPath [
    t3codeProviderTools
    pkgs.gh
    pkgs.git
    cloudflared
  ]}";

  # Antigravity ACP (Gemini backend) runs Python inside the AppImage FHS env.
  # Without a CA bundle it fails with:
  #   SSL: CERTIFICATE_VERIFY_FAILED / 502 Failed to connect to backend API.
  # /nix is always visible inside the FHS container, so point Python/Node/curl
  # at the Nix store bundle instead of relying on /etc/ssl being mounted.
  certBundle = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";

  # appimage-run normally hides host paths below /etc. T3 Code needs the
  # configured workspace to remain visible so provider processes can start in
  # the same directory selected by the desktop application.
  t3codeAppimageRun = pkgs.appimage-run.override {
    buildFHSEnv = args:
      pkgs.buildFHSEnv (args
        // {
          extraBwrapArgs =
            (args.extraBwrapArgs or [])
            ++ [
              "--bind /etc/nixos /etc/nixos"
              "--ro-bind /etc/ssl /etc/ssl"
            ]
            ++ pkgs.lib.optionals (builtins.pathExists /etc/static/ssl) [
              "--ro-bind /etc/static /etc/static"
            ];
        });
  };

  t3codeFallback = pkgs.symlinkJoin {
    name = "${pkgs.t3code.pname or "t3code"}-${pkgs.t3code.version or "wrapped"}-providers";
    paths = [pkgs.t3code];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      for program in "$out"/bin/*; do
        wrapProgram "$program" \
          --prefix PATH : "${providerPath}" \
          --set T3CODE_DISABLE_AUTO_UPDATE "1" \
          --set T3CODE_CLERK_PUBLISHABLE_KEY "pk_live_Y2xlcmsudDMuY29kZXMk" \
          --set T3CODE_CLERK_JWT_TEMPLATE "t3-relay" \
          --set T3CODE_CLERK_CLI_OAUTH_CLIENT_ID "hzxSgY2cH10sDU2r" \
          --set T3CODE_RELAY_URL "https://relay.t3.codes" \
          --set T3CODE_CLOUDFLARED_PATH "${lib.getExe cloudflared}" \
          --set SSL_CERT_FILE "${certBundle}" \
          --set NIX_SSL_CERT_FILE "${certBundle}" \
          --set NODE_EXTRA_CA_CERTS "${certBundle}" \
          --set REQUESTS_CA_BUNDLE "${certBundle}" \
          --set CURL_CA_BUNDLE "${certBundle}" \
          --run 'export DBUS_SESSION_BUS_ADDRESS="''${DBUS_SESSION_BUS_ADDRESS:-unix:path=''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus}"'
      done
    '';
  };

  # The built-in Electron updater cannot replace an application stored in the
  # immutable Nix store. Keep the official AppImage in user-writable storage so
  # both this updater and T3 Code's own update action can replace it.
  update = pkgs.writeShellApplication {
    name = "t3code-update";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      jq
      util-linux
    ];
    text = ''
      set -euo pipefail

      channel="''${1:-''${T3CODE_CHANNEL:-${channel}}}"
      state_dir="''${XDG_DATA_HOME:-$HOME/.local/share}/t3code/desktop"
      app="$state_dir/T3-Code.AppImage"
      version_file="$state_dir/version"
      mkdir -p "$state_dir"

      exec 9>"$state_dir/update.lock"
      flock 9

      metadata="$(${lib.getExe pkgs.curl} \
        --fail \
        --silent \
        --show-error \
        --retry 3 \
        --connect-timeout 10 \
        --max-time 30 \
        --header 'Accept: application/vnd.github+json' \
        --header 'X-GitHub-Api-Version: 2022-11-28' \
        --user-agent 't3code-update-nixos' \
        'https://api.github.com/repos/pingdotgg/t3code/releases?per_page=100')"

      # Select release matching the configured channel (nightly, preview, or stable).
      release="$(${lib.getExe pkgs.jq} --raw-output --arg channel "$channel" '
        def appimage:
          . as $release
          | $release.assets[]
          | select(.name | endswith("-x86_64.AppImage"))
          | [$release.tag_name, .browser_download_url, .digest]
          | @tsv;
        if $channel == "nightly" then
          (
            first(
              .[]
              | select(.draft | not)
              | select(.tag_name | test("nightly"; "i"))
              | appimage
            )
          ) // (
            first(
              .[]
              | select(.draft | not)
              | select(.tag_name | test("preview"; "i"))
              | appimage
            )
          )
        elif $channel == "preview" then
          (
            first(
              .[]
              | select(.draft | not)
              | select(.tag_name | test("preview"; "i"))
              | appimage
            )
          )
        else
          (
            first(
              .[]
              | select(.draft | not)
              | select(.prerelease | not)
              | select(.tag_name | test("preview|nightly"; "i") | not)
              | appimage
            )
          )
        end // (
          first(
            .[]
            | select(.draft | not)
            | select(.prerelease | not)
            | select(.tag_name | test("preview|nightly"; "i") | not)
            | appimage
          )
        ) // (
          first(
            .[]
            | select(.draft | not)
            | appimage
          )
        ) // empty
      ' <<<"$metadata")"

      if [[ -z "$release" ]]; then
        echo "No current x86_64 AppImage release found for T3 Code ($channel)" >&2
        exit 1
      fi

      IFS=$'\t' read -r tag url digest <<<"$release"
      if [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
        echo "Release $tag has no valid SHA-256 digest" >&2
        exit 1
      fi

      expected_hash="''${digest#sha256:}"
      if [[ -f "$version_file" && -f "$app" ]]; then
        installed_version="$(<"$version_file")"
        if [[ "$installed_version" == "$tag" ]]; then
          echo "T3 Code $tag is already installed"
          exit 0
        fi
      fi

      app_tmp="$(mktemp --tmpdir="$state_dir" '.T3-Code.AppImage.XXXXXX')"
      version_tmp="$(mktemp --tmpdir="$state_dir" '.version.XXXXXX')"
      cleanup() {
        rm -f "$app_tmp" "$version_tmp"
      }
      trap cleanup EXIT

      echo "Downloading T3 Code $tag"
      ${lib.getExe pkgs.curl} \
        --fail \
        --location \
        --show-error \
        --retry 3 \
        --connect-timeout 15 \
        --output "$app_tmp" \
        "$url"

      actual_hash="$(sha256sum "$app_tmp" | cut -d ' ' -f 1)"
      if [[ "$actual_hash" != "$expected_hash" ]]; then
        echo "SHA-256 mismatch for T3 Code $tag" >&2
        exit 1
      fi

      chmod 700 "$app_tmp"
      printf '%s\n' "$tag" >"$version_tmp"
      mv -f "$app_tmp" "$app"
      mv -f "$version_tmp" "$version_file"
      trap - EXIT
      echo "Installed T3 Code $tag"
    '';
  };

  t3codeDesktopLatest = pkgs.writeShellApplication {
    name = "t3code-desktop-latest";
    runtimeInputs = with pkgs; [
      cacert
      cloudflared
      coreutils
      t3codeAppimageRun
      update
      util-linux
    ];
    text = ''
      set -euo pipefail

      : "''${SSL_CERT_FILE:=${certBundle}}"
      export SSL_CERT_FILE NIX_SSL_CERT_FILE="$SSL_CERT_FILE"
      export NODE_EXTRA_CA_CERTS="$SSL_CERT_FILE"
      export REQUESTS_CA_BUNDLE="$SSL_CERT_FILE"
      export CURL_CA_BUNDLE="$SSL_CERT_FILE"

      app="''${XDG_DATA_HOME:-$HOME/.local/share}/t3code/desktop/T3-Code.AppImage"

      # Electron's safeStorage (connection catalog) needs the session bus
      # address explicitly: Chromium's DBus stack has no $XDG_RUNTIME_DIR/bus
      # fallback, and without it isEncryptionAvailable() is false and saving
      # connections fails with "Desktop secure storage is unavailable".
      export DBUS_SESSION_BUS_ADDRESS="''${DBUS_SESSION_BUS_ADDRESS:-unix:path=''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus}"

      # A nightly AppImage is ~290 MB, so a blocking refresh can hold the
      # window back for minutes. Once one is installed, refresh in the
      # background; the new release is used on the next launch.
      if [[ -x "$app" ]]; then
        setsid ${lib.getExe update} >/dev/null 2>&1 &
      elif ! ${lib.getExe update}; then
        echo "Could not refresh T3 Code; using the newest installed version" >&2
      fi

      export PATH="${providerPath}:$PATH"
      export T3CODE_DISABLE_AUTO_UPDATE=1
      export T3CODE_CLERK_PUBLISHABLE_KEY="pk_live_Y2xlcmsudDMuY29kZXMk"
      export T3CODE_CLERK_JWT_TEMPLATE="t3-relay"
      export T3CODE_CLERK_CLI_OAUTH_CLIENT_ID="hzxSgY2cH10sDU2r"
      export T3CODE_RELAY_URL="https://relay.t3.codes"
      export T3CODE_CLOUDFLARED_PATH="${lib.getExe cloudflared}"
      if [[ -x "$app" ]]; then
        export APPIMAGE="$app"
        exec ${lib.getExe t3codeAppimageRun} "$app" --no-sandbox "$@"
      fi

      echo "No downloaded T3 Code release is available; using the Nix fallback" >&2
      exec ${lib.getExe' t3codeFallback "t3code-desktop"} "$@"
    '';
  };

  desktop = pkgs.symlinkJoin {
    name = "t3code-latest-with-fallback";
    paths = [
      t3codeFallback
      t3codeDesktopLatest
      update
    ];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      rm -f "$out/bin/t3code-desktop"
      makeWrapper ${lib.getExe t3codeDesktopLatest} "$out/bin/t3code-desktop"
    '';
  };

  # Headless hosts have no reason to carry a 3.2 GB Electron closure for a
  # command line client; see cli.nix for the runtime-resolving `t3` they use
  # instead.
  runtimeCli = pkgs.callPackage ./cli.nix {};

  # `t3` on its own, carrying the same relay, cloudflared and CA bundle
  # environment the desktop app gets. Desktop hosts already receive it through
  # `desktop`; headless hosts need it for `t3 serve`, `t3 theme` and
  # `t3 connect`, which is the whole point of running T3 Connect on lenovo.
  t3cli =
    if cli == null
    then t3codeFallback
    else cli;

  # Environment themes live in ~/.t3/userdata/themes and are looked up by id, so
  # there is no store path to symlink and nothing to install -- only a command.
  # `publish` is the declarative half (copy a JSON file where T3 looks for it),
  # the rest just forwards to the CLI so every host reaches the same binary.
  theme = pkgs.writeShellApplication {
    name = "t3code-theme";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      set -euo pipefail
      themes_dir="''${T3CODE_HOME:-$HOME/.t3}/userdata/themes"

      case "''${1-}" in
        ""|show)
          exec ${t3cli}/bin/t3 theme show
          ;;
        publish)
          shift
          if [[ $# -lt 1 ]]; then
            echo "usage: t3code-theme publish <theme.json> [theme-id]" >&2
            exit 2
          fi
          mkdir -p "$themes_dir"
          id="''${2-$(basename "$1" .json)}"
          install -m 644 "$1" "$themes_dir/$id.json"
          echo "Published theme $id into $themes_dir"
          ;;
        set|clear)
          exec ${t3cli}/bin/t3 theme "$@"
          ;;
        *)
          echo "usage: t3code-theme {show|publish <file.json> [id]|set <theme>|clear}" >&2
          exit 2
          ;;
      esac
    '';
  };

  # T3 Connect is the relay tunnel that makes this machine reachable from the
  # phone and the other desktops without router forwarding. Authorization is an
  # interactive Clerk OAuth flow and the credential lands in ~/.t3, so it cannot
  # be declarative -- what the flake owns is the binary, cloudflared and the CA
  # bundle the relay client needs, all of which the wrapper already carries.
  connect = pkgs.writeShellApplication {
    name = "t3connect";
    text = ''
      exec ${t3cli}/bin/t3 connect "$@"
    '';
  };

  notify = pkgs.writeShellApplication {
    name = "t3code-notify";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      libnotify
      desktop
    ];
    text = ''
      set +e

      start_epoch="$(date +%s)"
      t3 "$@"
      status="$?"
      end_epoch="$(date +%s)"
      elapsed="$((end_epoch - start_epoch))"

      minutes="$((elapsed / 60))"
      seconds="$((elapsed % 60))"
      if [ "$minutes" -gt 0 ]; then
        duration="''${minutes}m ''${seconds}s"
      else
        duration="''${seconds}s"
      fi

      if [ "$status" -eq 0 ]; then
        title="T3 Code finished"
        body="Ready for the next prompt after $duration."
        urgency="normal"
        priority="default"
      else
        title="T3 Code stopped"
        body="Exited with status $status after $duration."
        urgency="critical"
        priority="high"
      fi

      notify-send --app-name="T3 Code" --urgency="$urgency" "$title" "$body" >/dev/null 2>&1 || true

      topic="''${T3CODE_NTFY_TOPIC:-}"
      topic_file="''${XDG_CONFIG_HOME:-$HOME/.config}/t3code-notify/ntfy-topic"
      if [ -z "$topic" ] && [ -r "$topic_file" ]; then
        topic="$(head -n1 "$topic_file" | tr -d '[:space:]')"
      fi

      if [ -n "$topic" ]; then
        server="''${T3CODE_NTFY_SERVER:-https://ntfy.sh}"
        curl \
          --fail \
          --silent \
          --show-error \
          --max-time 8 \
          -H "Title: $title" \
          -H "Priority: $priority" \
          -H "Tags: computer" \
          -d "$body" \
          "$server/$topic" >/dev/null 2>&1 || true
      fi

      exit "$status"
    '';
  };
in {
  inherit connect desktop notify runtimeCli theme update;

  # Exposed so a host can put the npm-first provider CLIs on the login PATH too:
  # T3 Code's "update providers" refreshes the npm copies, so the shell tracks
  # the same versions the app runs instead of frozen nixpkgs builds.
  providerClaude = t3codeClaude;
  providerCodex = t3codeCodex;
  providerOpencode = t3codeOpencode;
}
