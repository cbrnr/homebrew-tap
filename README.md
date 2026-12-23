# Homebrew tap for Quarto

An unofficial [Homebrew](https://brew.sh) tap with a `quarto` **formula** that builds [Quarto](https://quarto.org) from source against Homebrew's own `deno`, `pandoc`, `esbuild` and `typst`. Unlike the cask, it also works on Linux.

## Install

You need Homebrew 7 or later (`brew update`). If you have the `quarto` cask installed, remove it first, because both install a `quarto` command:

```sh
brew uninstall --cask quarto
brew install cbrnr/tap/quarto
```

Upgrade and uninstall work as usual (`brew upgrade quarto`, `brew uninstall quarto`).

## Platforms

| Platform | Install |
|---|---|
| macOS 26 (Tahoe), Apple Silicon | prebuilt bottle |
| Linux x86_64 | prebuilt bottle |
| Other macOS versions, Linux on ARM | builds from source |
| Intel macOS | not supported |

## Differences from the official Quarto installer

- **Dependency versions.** Quarto pins specific versions of Pandoc, Deno, esbuild and Typst. This formula uses whatever versions Homebrew currently ships, which are often newer. The exception is Dart Sass: Quarto needs 1.x but Homebrew ships 2.x, so the formula downloads its own copy.
- **Typst.** Quarto finds Typst only through the `QUARTO_TYPST` variable, which the formula sets. `typst-gather` is built from source.
- **deno_dom.** The native plugin is not included, so Quarto falls back to its slower WASM version.

## Reporting problems

Open an issue in this repository: <https://github.com/cbrnr/homebrew-tap/issues>. Include the output of `brew config` and `quarto check`. For problems that also occur with the official Quarto installer, report them to [quarto-dev/quarto-cli](https://github.com/quarto-dev/quarto-cli/issues) instead.

## Maintenance

New Quarto releases are picked up daily by an autobump workflow, which opens a pull request. CI builds and tests each pull request on macOS and Linux.

### Publishing a new Quarto version

**Do not merge the pull request.** The publish workflow adds the commits and bottles to `main` itself and closes the pull request.

1. Check that the `dart-sass` and `typst-gather` resources in [`Formula/quarto.rb`](Formula/quarto.rb) match `DARTSASS` and `TYPST_GATHER` in Quarto's [`configuration`](https://github.com/quarto-dev/quarto-cli/blob/main/configuration) file (select the new version's tag). The autobump does not update them. If they differ, push a fix to the pull request branch.
2. Wait until both `test-bot` checks pass.
3. Run the `brew pr-pull` workflow with the pull request number, either from the [Actions tab](https://github.com/cbrnr/homebrew-tap/actions/workflows/publish.yml) ("Run workflow") or with:

   ```sh
   gh workflow run publish.yml -f pull_request=<number>
   ```

4. After the workflow succeeds, run `git pull` to update your local `main`.

See [Homebrew's tap documentation](https://docs.brew.sh/How-to-Create-and-Maintain-a-Tap) for how this works.
