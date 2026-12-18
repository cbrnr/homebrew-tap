class Quarto < Formula
  desc "Scientific and technical publishing system built on Pandoc"
  homepage "https://quarto.org/"
  url "https://github.com/quarto-dev/quarto-cli/archive/refs/tags/v1.11.9.tar.gz"
  sha256 "dbcd45ec45554f4aca64fadc25defdd54bb8da83e1e279e42cb1aef144a2e2ea"
  license "MIT"
  revision 1

  # Upstream tags prereleases (e.g. v1.11.x) without a suffix, so only
  # consider the release marked as latest on GitHub.
  livecheck do
    url :stable
    strategy :github_latest
  end

  bottle do
    root_url "https://github.com/cbrnr/homebrew-tap/releases/download/quarto-1.11.9"
    sha256 cellar: :any_skip_relocation, arm64_tahoe:  "c354890aeec0ce61dbc7e19fadc6c2458754e34e89cfaf52b066a2b83ddcaebe"
    sha256 cellar: :any,                 x86_64_linux: "971f6a9e535c577355dea4fa1a623e67492e04161800338dc94416cdebad34c3"
  end

  depends_on "node" => :build
  depends_on "rust" => :build

  depends_on "deno"
  depends_on "esbuild"
  depends_on "pandoc"
  depends_on "typst"

  # Quarto 1.11 needs Dart Sass 1.x, but homebrew-core's `dart-sass` is 2.x.
  # Return to the homebrew-core dependency once Quarto supports Dart Sass 2.
  # Keep in sync with `DARTSASS` in the `configuration` file.
  on_macos do
    on_arm do
      resource "dart-sass" do
        url "https://github.com/sass/dart-sass/releases/download/1.101.0/dart-sass-1.101.0-macos-arm64.tar.gz"
        sha256 "6ca9013f22749719b12f1849ad5f57452599358027c6556f134f84c702cce9c1"
      end
    end
    on_intel do
      resource "dart-sass" do
        url "https://github.com/sass/dart-sass/releases/download/1.101.0/dart-sass-1.101.0-macos-x64.tar.gz"
        sha256 "5c7720a57ff716f0be5c43a19d4ea5a5542a501ac338d1788186d116888dd2d7"
      end
    end
  end

  on_linux do
    # typst-gather links OpenSSL through `openssl-sys` (macOS uses Security.framework).
    # The locked openssl-sys 0.9.111 doesn't support OpenSSL 4.
    depends_on "openssl@3"

    on_arm do
      resource "dart-sass" do
        url "https://github.com/sass/dart-sass/releases/download/1.101.0/dart-sass-1.101.0-linux-arm64.tar.gz"
        sha256 "fe3abb3697d5c835cb5fda9fb899dd1321dc031d75255bacd21917cb897ad944"
      end
    end
    on_intel do
      resource "dart-sass" do
        url "https://github.com/sass/dart-sass/releases/download/1.101.0/dart-sass-1.101.0-linux-x64.tar.gz"
        sha256 "13c47fe50f707df6d5c2ea8e612ab3ce3b81e351c31f0ebb43072ca7781ad3da"
      end
    end
  end

  # Keep in sync with `TYPST_GATHER` in the `configuration` file.
  resource "typst-gather" do
    url "https://github.com/quarto-dev/typst-gather/archive/refs/tags/v0.2.3.tar.gz"
    sha256 "dc04f2285b0b0d4b981f14f6a3ed02a09ca9b91aa7e56509ecd25c7ab5a25ee3"
  end

  def fetch
    setup_build_environment

    resource("typst-gather").stage do
      system "cargo", "fetch", *std_cargo_fetch_args
    end

    # With QUARTO_VENDOR_BINARIES=false, `quarto-bld configure` fails unless
    # typst-gather is on PATH, although it is not needed until `prepare-dist`.
    # Satisfy the check with a stub until it is built in `install`.
    # https://github.com/orgs/quarto-dev/discussions/14888
    typst_gather_stub = buildpath/"homebrew-fetch-bin/typst-gather"
    typst_gather_stub.dirname.mkpath
    typst_gather_stub.write "#!/bin/sh\nexit 0\n"
    chmod 0755, typst_gather_stub
    ENV.prepend_path "PATH", typst_gather_stub.dirname

    # `configure.sh` vendors Deno dependencies with `deno install`, which no
    # longer works with current Deno and fails silently, so cache all build and
    # runtime entry points explicitly.
    system "bash", "configure.sh"
    system formula_opt_bin("deno")/"deno", "cache",
           "--allow-import",
           "--no-config",
           "--import-map=#{buildpath}/src/import_map.json",
           "package/src/bld.ts",
           "package/scripts/deno_std/deno_std.ts",
           "src/quarto.ts",
           "src/vendor_deps.ts",
           "tools/deno-esbuild-bundle.ts"
  end

  def install
    setup_build_environment

    # Other dependencies pull in openssl@4, which pkg-config would find first.
    ENV["OPENSSL_DIR"] = formula_opt_prefix("openssl@3") if OS.linux?

    typst_gather_prefix = buildpath/"typst-gather-prefix"
    resource("typst-gather").stage do
      system "cargo", "install", *std_cargo_args(root: typst_gather_prefix)
    end
    ENV["QUARTO_TYPST_GATHER"] = typst_gather_prefix/"bin/typst-gather"
    ENV.prepend_path "PATH", typst_gather_prefix/"bin"
    ENV["NPM_CONFIG_OFFLINE"] = "true"

    system "bash", "package/src/quarto-bld", "prepare-dist", "--set-version", version.to_s
    system "bash", "package/src/quarto-bld", "make-installer-dir", "--set-version", version.to_s

    libexec.install (buildpath/"homebrew-dist").children
    # `prepare-dist` leaves this empty when binaries aren't vendored.
    (libexec/"bin/tools").rmdir
    (libexec/"bin").install typst_gather_prefix/"bin/typst-gather"
    libexec.install dart_sass_buildpath

    # The VS Code extension adds the first path reported by `quarto --paths`
    # to integrated terminals. Make that internal entry point safe to invoke
    # directly as well as through Homebrew's public symlink.
    quarto_launcher = libexec/"bin/quarto"
    quarto_real = libexec/"bin/quarto-real"
    quarto_launcher.rename quarto_real
    quarto_launcher.write_env_script quarto_real, tool_env(opt_libexec/"dart-sass/sass").merge(
      "QUARTO_SHARE_PATH"   => opt_libexec/"share/quarto",
      "QUARTO_TYPST_GATHER" => opt_libexec/"bin/typst-gather",
    )
    bin.install_symlink quarto_launcher
  end

  private

  def tool_env(dart_sass)
    {
      "QUARTO_DART_SASS" => dart_sass,
      "QUARTO_DENO"      => formula_opt_bin("deno")/"deno",
      "QUARTO_ESBUILD"   => formula_opt_bin("esbuild")/"esbuild",
      "QUARTO_PANDOC"    => formula_opt_bin("pandoc")/"pandoc",
      "QUARTO_TYPST"     => formula_opt_bin("typst")/"typst",
    }
  end

  def dart_sass_buildpath
    buildpath/"dart-sass"
  end

  def setup_build_environment
    dist = buildpath/"homebrew-dist"
    # Keep the cache outside of `dist`, which is installed into `libexec`.
    deno_dir = buildpath/".deno_cache"
    # `quarto-bld configure` copies its launcher here without creating it.
    (dist/"bin").mkpath

    ENV["DENO_DIR"] = deno_dir
    ENV["QUARTO_VENDOR_BINARIES"] = "false"
    ENV["QUARTO_NO_SYMLINK"] = "1"
    ENV["QUARTO_DIST_PATH"] = dist
    ENV["QUARTO_SHARE_PATH"] = dist/"share/quarto"
    ENV["QUARTO_DENO_DIR"] = deno_dir
    ENV["DENO_BIN_PATH"] = formula_opt_bin("deno")/"deno"
    ENV["DENO_DOM_PLUGIN"] = ""
    ENV["NPM_CONFIG_IGNORE_SCRIPTS"] = "true"
    # Staged into `buildpath` so it is usable during both `fetch` and `install`.
    resource("dart-sass").stage(dart_sass_buildpath) unless dart_sass_buildpath.exist?
    tool_env(dart_sass_buildpath/"sass").each { |key, value| ENV[key] = value }
  end

  test do
    assert_equal version.to_s, shell_output("#{bin}/quarto --version").strip

    # The cross-reference and callout exercise Quarto's Lua filters, which can
    # break when Homebrew's Pandoc is newer than the version Quarto pins.
    (testpath/"test.qmd").write <<~MARKDOWN
      ---
      title: Homebrew test
      ---

      See @tbl-numbers.

      | A | B |
      |---|---|
      | 1 | 2 |

      : Numbers {#tbl-numbers}

      ::: {.callout-note}
      Quarto rendered this callout.
      :::
    MARKDOWN

    system bin/"quarto", "render", "test.qmd", "--to", "html"
    html = (testpath/"test.html").read
    assert_match "href=\"#tbl-numbers\"", html
    assert_match "Table&nbsp;1", html
    assert_match "callout-note", html

    system bin/"quarto", "render", "test.qmd", "--to", "typst"
    assert_path_exists testpath/"test.pdf"
  end
end
