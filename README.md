# msfpro-update

`msfpro-update` is a standalone updater modeled on `msfupdate` / `mspupdate` that
downloads Metasploit Framework content from
[rapid7/metasploit-framework](https://github.com/rapid7/metasploit-framework) and
installs it into an existing **Metasploit Pro** installation (for example
`/opt/metasploit`).

It is useful when Metasploit Pro's licensed `msfupdate` cannot run (for example,
because the product is unregistered or the Rapid7 update service is unavailable)
and you want the current Framework exploits, auxiliary modules and other module
types in Pro.

## What it updates

By default, all Metasploit Framework module types are updated in the Framework
gem bundled with Metasploit Pro
(`apps/pro/vendor/bundle/ruby/<ruby>/gems/metasploit-framework-<version>/modules`):

| Type | Description | Destination |
| --- | --- | --- |
| `exploits` | Exploit modules | `modules/exploits/` |
| `auxiliary` (alias `aux`) | Auxiliary, scanner and admin modules | `modules/auxiliary/` |
| `post` | Post-exploitation modules | `modules/post/` |
| `payloads` | Payload modules | `modules/payloads/` |
| `encoders` | Payload encoders | `modules/encoders/` |
| `nops` | NOP generators | `modules/nops/` |
| `evasion` | Evasion modules | `modules/evasion/` |
| `data` | Framework data files | `data/` |
| `scripts` | Framework scripts | `scripts/` |
| `plugins` | Framework plugins | `plugins/` |

The last three (`data`, `scripts`, `plugins`) are optional and enabled with
`--with-data`, `--with-scripts`, `--with-plugins`, `--types data,scripts,plugins`
or `--all`.

Metasploit Pro's own proprietary modules (under `apps/pro/modules/` and
metamodules) are never touched.

## Features

- Downloads the official GitHub archive tarball directly (streaming, no full git
  clone, no 1+ GB history); extraction happens in a temporary directory and only
  selected paths are unpacked.
- Works with branches, tags or commit SHAs (`--branch` / `--ref`, default
  `master`).
- Supports offline archives via `--offline-file FILE` (`.tar.gz` from GitHub).
- Preserves custom/local modules: files are overlaid, unchanged files are not
  rewritten. `--clean` removes only files recorded as installed by a previous
  run that no longer exist upstream.
- Stores update metadata in `<modules_dir>/.msfpro-update.json` (source ref,
  commit SHA when available, categories, counts, installed file manifest).
- `--check` compares installed commit with the remote ref without changing
  files (exit code `0` = up to date, `1` = update available).
- `--dry-run` downloads and compares without writing anything.
- Re-running when already at the same ref/commit skips the download; use
  `--force` to re-download and verify files.
- Respects `HTTP_PROXY` / `HTTPS_PROXY` / `NO_PROXY`; supports `GITHUB_TOKEN`
  for commit lookups if needed.
- Standard-library-only Ruby script; no gems required.

## Requirements

- Ruby 3.x (system Ruby or `/opt/metasploit/ruby/bin/ruby`).
- Read access to the Pro installation; write access requires `root` (or
  `--dest` pointing at a directory you own).
- Network access to `github.com` unless using `--offline-file`.

## Project layout

```text
msfpro-update/
├── sources/
│   └── msfpro-update          # Self-contained executable (Ruby standard library only)
├── test/
│   └── msfpro_update_test.rb  # Minitest suite using synthetic offline archives
├── Makefile                   # check, test, install and uninstall targets
├── LICENSE                    # MIT license
├── README.md
└── .gitignore
```

The tool is intentionally a single deployable script under `sources/` so the same
file can be copied directly into Metasploit Pro's engine directory.

## Installation

From a checkout of this repository:

```sh
make test
sudo make install
```

`make install` copies `sources/msfpro-update` to
`/opt/metasploit/apps/pro/engine/msfpro-update` and symlinks it to
`/usr/local/bin/msfpro-update`. Override `PRO_DIR`, `PREFIX` or `BINDIR` if
needed, for example:

```sh
sudo make install PRO_DIR=/opt/metasploit BINDIR=/usr/local/bin
```

Manual installation equivalent:

```sh
sudo install -m 0755 sources/msfpro-update /opt/metasploit/apps/pro/engine/msfpro-update
sudo ln -sf /opt/metasploit/apps/pro/engine/msfpro-update /usr/local/bin/msfpro-update
```

To remove the installed command:

```sh
sudo make uninstall
```

## Development

Run syntax checking and the test suite (no network access or root required):

```sh
make check
make test
```

Tests build temporary Metasploit Pro-like directory trees and synthetic
Framework `.tar.gz` archives, covering offline installs, type selection and
aliases, dry runs, clean mode, destination overrides, unsafe archive paths and
documented exit codes.

When invoked from `/usr/local/bin/msfpro-update` (symlink) or from inside
`/opt/metasploit`, the script resolves its real path and auto-detects
`/opt/metasploit` as the Pro directory. `--pro-dir DIR` or `MSF_PRO_DIR=DIR`
can override this.

## Usage

```sh
# Update all module types (exploits, auxiliary, post, payloads, encoders, nops, evasion)
sudo msfpro-update

# Only exploits, aux and post
sudo msfpro-update --types exploits,aux,post

# Use the Framework branch matching Metasploit Framework 6.5.x in this Pro build
sudo msfpro-update --ref 6.5

# Update everything including data, scripts and plugins
sudo msfpro-update --all

# Preview changes without modifying files
msfpro-update --dry-run

# Check whether installed modules match GitHub
msfpro-update --check

# Offline update from a downloaded GitHub tarball
sudo msfpro-update --offline-file ~/metasploit-framework-master.tar.gz

# Remove files installed by a previous run that no longer exist upstream
sudo msfpro-update --clean

# Point at a non-default Pro installation or custom modules directory
sudo msfpro-update --pro-dir /opt/metasploit
sudo msfpro-update --dest /tmp/test/modules --offline-file framework.tar.gz
```

Run `msfpro-update --help` for all options and `msfpro-update --list` for the
content types.

## After updating

Restart Metasploit Pro so its framework/engine reloads the module metadata:

```sh
sudo /opt/metasploit/ctlscript.sh restart
```

New modules sometimes depend on Framework library changes newer than the
bundled gem. If a freshly downloaded module fails to load, use the branch
matching your bundled Framework version (for example `--ref 6.5` for
Framework 6.5.x) or update Metasploit Pro itself through Rapid7.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Success, already up to date, or `--check` found no update |
| `1` | Update available (`--check`), or generic error |
| `2` | Invalid arguments/content type |
| `12` | Metasploit Pro install or Framework gem not found |
| `13` | Insufficient write permissions (run with `sudo`) |
| `14` | Offline update file missing/unreadable |
| `15` | Download/archive error |
| `16` | Archive layout/extraction error |
| `17` | Refusing to overwrite a directory with a file |
| `32` | Command-line option parsing error |

## Disclaimer

- This project is **not affiliated with, sponsored by, or endorsed by Rapid7**.
- Metasploit and Metasploit Pro are trademarks of Rapid7, Inc.
- You must have your own licensed Metasploit Pro installation and use this tool
  only in environments you are authorized to test or administer.
- Updating the Metasploit Framework gem bundled with Metasploit Pro is an
  unsupported modification of the Pro installation. It may affect Rapid7
  support eligibility, warranty, or compatibility with future Pro updates.
- This tool downloads the public Metasploit Framework repository from GitHub at
  runtime. It does not include or redistribute Metasploit Framework or
  Metasploit Pro source code, and it does not bypass Pro licensing or Rapid7's
  update service.
- Metasploit Framework itself is distributed under BSD-3-Clause, with some
  third-party components under other licenses (see the Framework's `LICENSE`
  file for details).

## License

This project is licensed under the [MIT License](LICENSE).
