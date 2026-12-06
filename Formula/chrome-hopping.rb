class ChromeHopping < Formula
  desc "macOS menu bar app for instant Chrome profile switching"
  homepage "https://www.amirtito.com/vibe/chrome_hopping/"
  url "https://github.com/tito-sec/chrome_hopping/archive/refs/tags/v2.0.0.tar.gz"
  sha256 "31b8fde00e735563b613bb341fc2b4609fcbaa7186a48e6ccb7e0c2b54e9a448"
  license "PolyForm-Noncommercial-1.0.0"
  head "https://github.com/tito-sec/chrome_hopping.git", branch: "main"

  # Built from source on the user's Mac: the app is never "downloaded", so it gets no
  # quarantine flag and needs no Apple notarization. Swift comes with the free Command Line
  # Tools, which Homebrew already requires — no need for the full Xcode app.
  depends_on macos: :monterey

  def install
    # Signed ad-hoc here: Homebrew's sandbox (and its temporary HOME) can't reach the login
    # keychain, during install or post-install. `chrome-hopping --sign` re-signs it afterwards.
    with_env(CH_ADHOC_SIGN: "1") do
      system "./scripts/build-app.sh", buildpath/"out", version.to_s
    end
    prefix.install buildpath/"out/Chrome Hopping.app"
    libexec.install "scripts/sign-app.sh"

    (bin/"chrome-hopping").write <<~SH
      #!/bin/bash
      APP="#{opt_prefix}/Chrome Hopping.app"
      case "$1" in
        --diagnose)
          exec "$APP/Contents/MacOS/ChromeHopping" --diagnose ;;
        --sign)
          # Re-sign with the stable local certificate (created on first use) so macOS
          # permissions survive upgrades, then restart the app if it's running.
          "#{opt_libexec}/sign-app.sh" "$APP" || exit 1
          if pgrep -xq ChromeHopping; then
            pkill -x ChromeHopping; sleep 1; open "$APP"
          fi
          exit 0 ;;
      esac
      exec open "$APP"
    SH
  end

  # `brew services start chrome-hopping` starts it now and at every login.
  # opt_prefix stays the same across upgrades, so login keeps working after `brew upgrade`.
  service do
    run [opt_prefix/"Chrome Hopping.app/Contents/MacOS/ChromeHopping"]
    keep_alive false
    log_path var/"log/chrome-hopping.log"
    error_log_path var/"log/chrome-hopping.log"
  end

  def caveats
    <<~EOS
      Start Chrome Hopping now and at every login:
        brew services start chrome-hopping

      The ⇄ icon appears in your menu bar.

      Recommended — run now and after every `brew upgrade`:
        chrome-hopping --sign
      This signs the app with a free local certificate (created in your login keychain
      the first time), so macOS permissions survive upgrades. Its key can't be exported,
      and macOS asks for your password each time it's used — click "Allow", never
      "Always Allow". Without it, you'll need to re-grant both permissions below after
      every upgrade.

      Chrome Hopping needs two permissions (System Settings → Privacy & Security):
        • Accessibility    — to bring Chrome windows to the front
        • Full Disk Access — to read Chrome's profile list
      Add "#{opt_prefix}/Chrome Hopping.app" with the + button in each list
      (in the file picker press ⌘⇧G and paste the path).

      Upgrading from v1 (Python)? Remove the old login item:
        launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.chrome-hopping.plist 2>/dev/null
        rm -f ~/Library/LaunchAgents/com.chrome-hopping.plist
        rm -rf ~/.chrome-hopping/venv ~/.chrome-hopping/*.py ~/.chrome-hopping/__pycache__
      Your renamed profiles and usage history are kept.

      Troubleshooting:
        chrome-hopping --diagnose
    EOS
  end

  test do
    assert_predicate prefix/"Chrome Hopping.app/Contents/MacOS/ChromeHopping", :executable?
    system "codesign", "--verify", prefix/"Chrome Hopping.app"
  end
end
