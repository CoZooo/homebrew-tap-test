class MslxDaemon < Formula
  desc "Cross-platform MC Server Manager"
  homepage "https://mslx.mslmc.cn/"

  version "1.5.5.1"

  if Hardware::CPU.arm?
    url "https://github.com/MSLTeam/MSLX/releases/download/v1.5.5.1/MSLX-Daemon_v1.5.5.1_osx-arm64.tar.gz"
    sha256 "ffa3f02251e732c5bbb2129e0026f7318a22a21cfa94b9abd6e95091f75e580e"
  end

  if Hardware::CPU.intel?
    url "https://github.com/MSLTeam/MSLX/releases/download/v1.5.5.1/MSLX-Daemon_v1.5.5.1_osx-x64.tar.gz"
    sha256 "12933e18a91dc7ceee58f534926e417438f9569752b276008cbe270183fea97f"
  end

  livecheck do
    url "https://github.com/MSLTeam/MSLX.git"
    strategy :github_latest
  end

  depends_on :macos
  depends_on "wget"

  def install
    libexec.mkpath
    system "wget", "https://dot.net/v1/dotnet-install.sh", "-O", "dotnet-install.sh"
    chmod "+x", "dotnet-install.sh"
    system "./dotnet-install.sh", "--install-dir", "#{libexec}/dotnet", "--channel", "10.0"
    rm "dotnet-install.sh"
    libexec.install "MSLX-Daemon"
    (bin/"mslx").write <<~EOS
      #!/bin/bash
      export DOTNET_ROOT="#{libexec}/dotnet"
      export PATH="#{libexec}/dotnet:$PATH"
      DATA_DIR="$HOME/Library/Application Support/MSLX/MSLXData"
      DAEMON_DATA="$DATA_DIR/DaemonData"
      DATA_LINK="#{libexec}/DaemonData"
      INIT_LOG="$DATA_DIR/mslx-init.log"
      ACCOUNT_FILE="$DAEMON_DATA/默认账户信息.txt"

      mkdir -p "$DATA_DIR" "$DAEMON_DATA"
      if [ -e "$DATA_LINK" ] && [ ! -L "$DATA_LINK" ]; then
        cp -R "$DATA_LINK/." "$DAEMON_DATA/"
        rm -rf "$DATA_LINK"
      fi
      ln -sfn "$DAEMON_DATA" "$DATA_LINK"

      cd "#{libexec}"
      if ! command -v #{libexec}/dotnet/dotnet &> /dev/null; then
        echo "错误：.NET 运行时未正确安装" >&2
        exit 1
      fi
      if [ ! -f "$INIT_LOG" ]; then
        echo "=== MSLX 首次运行初始化 - $(date) ===" > "$INIT_LOG"
        "#{libexec}/MSLX-Daemon" >> "$INIT_LOG" 2>&1 &
        DAEMON_PID=$!
        trap 'kill "$DAEMON_PID" 2>/dev/null || true' INT TERM EXIT
        while [ ! -f "$ACCOUNT_FILE" ] && kill -0 "$DAEMON_PID" 2>/dev/null; do
          sleep 1
        done
        if [ ! -f "$ACCOUNT_FILE" ]; then
          wait "$DAEMON_PID"
          STATUS=$?
          rm -f "$INIT_LOG"
          echo "错误：未生成默认账户信息文件" >&2
          [ "$STATUS" -ne 0 ] && exit "$STATUS"
          exit 1
        fi
        cat "$ACCOUNT_FILE"
        wait "$DAEMON_PID"
        STATUS=$?
        trap - INT TERM EXIT
        exit "$STATUS"
      else
        exec "#{libexec}/MSLX-Daemon"
      fi
    EOS
    chmod "+x", bin/"mslx"
  end

  def post_install
    system HOMEBREW_BREW_FILE, "services", "start", name
  end

  def caveats
    <<~EOS
      数据目录: ~/Library/Application Support/MSLX/MSLXData/DaemonData
      安装日志: ~/Library/Application Support/MSLX/MSLXData/mslx-init.log
      运行日志: #{var}/log/mslx.log

      MSLX-Daemon 服务已自动启动。如需停止，请运行：
        brew services stop mslx-daemon

      首次安装后，请查看安装日志获取初始管理员账号信息：
        cat "$HOME/Library/Application Support/MSLX/MSLXData/DaemonData/默认账户信息.txt"

      如需彻底卸载（包括用户数据），请运行：
        brew zap mslx-daemon
    EOS
  end

  service do
    run [opt_bin/"mslx"]
    keep_alive true
    log_path var/"log/mslx.log"
    error_log_path var/"log/mslx-error.log"
  end

  def zap
    data_dir = Dir.home/"Library/Application Support/MSLX/MSLXData/DaemonData"
    data_dir.rm_r if data_dir.exist?
    init_log = Dir.home/"Library/Application Support/MSLX/MSLXData/mslx-init.log"
    init_log.delete if init_log.exist?
  end

  test do
    assert_path_exists bin/"mslx"
    assert_predicate bin/"mslx", :executable?
    assert_path_exists libexec/"MSLX-Daemon",
                       "Main executable not found"
    assert_path_exists libexec/"dotnet",
                       ".NET installation failed"
  end
end
