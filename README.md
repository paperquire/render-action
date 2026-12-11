# PaperQuire Render Action

Render Markdown files to branded, print-ready PDFs in GitHub Actions, using the same
templates and engine as the [PaperQuire](https://paperquire.com) desktop app: cover pages,
tables of contents, Mermaid diagrams, callouts and your brand color.

The action runs on **macOS Apple Silicon runners** (`macos-15` or `macos-latest`). It installs
PaperQuire with Homebrew and calls its `paperquire` command line.

## Usage

```yaml
name: Docs

on:
  push:
    paths: ['docs/**']

jobs:
  pdf:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v4

      - uses: paperquire/render-action@v1
        id: render
        with:
          files: docs/*.md
          template: technical-design
          output: build/pdfs
          args: --toc

      - uses: actions/upload-artifact@v4
        with:
          name: pdfs
          path: build/pdfs
```

## Inputs

| Input | Required | Default | Description |
| --- | --- | --- | --- |
| `files` | yes | | One or more glob patterns, separated by spaces or newlines. `**` matches folders recursively, e.g. `docs/**/*.md`. |
| `template` | no | `minimal-clean` | Template ID, or a path to a `.pqt` template file. IDs: `architecture`, `brd`, `compliance-report`, `corporate-branded`, `executive-report`, `functional-spec`, `minimal-clean`, `project-plan`, `technical-design`, `tech-spec`. An unknown ID fails the step. |
| `output` | no | `output/` | Directory for the PDFs. Each file is named after its source (`guide.md` becomes `guide.pdf`); two sources with the same name fail the step before anything is rendered. |
| `args` | no | | Extra `paperquire render` flags, e.g. `--toc --page-size A4 --watermark DRAFT`. See the [CLI reference](https://paperquire.com/docs/cli.html). |
| `license` | no | | A PaperQuire license token. Pass it from a secret: `license: ${{ secrets.PAPERQUIRE_LICENSE }}`. |

A `.paperquire.yml` in your repository is picked up too, so template and branding can live
there instead of in the workflow.

## Outputs

| Output | Description |
| --- | --- |
| `pdf-files` | Newline-separated paths of the generated PDFs |
| `count` | Number of PDFs generated |

## Licensing and limits

Without a license, PaperQuire's free tier renders up to **3 files per day**. Each GitHub
runner starts fresh, so in practice that is 3 files per job; the step fails clearly on the
fourth. Free use is for personal, non-commercial projects. For work use or more files, add a
[Pro license](https://paperquire.com/pricing.html) as a repository secret and pass it with
`license`. The action never prints license details.

## Why macOS?

PaperQuire's released builds are for Apple Silicon. GitHub's `macos-15` and `macos-latest`
runners are Apple Silicon and free for public repositories; private repositories are billed
at GitHub's macOS rate.

## License

The action itself is MIT licensed. PaperQuire is proprietary software, free for personal use.
