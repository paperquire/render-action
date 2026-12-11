#!/usr/bin/env bash
# Renders the files matched by INPUT_FILES to PDF with the paperquire CLI.
# Inputs come from action.yml as environment variables. Never prints license details:
# `paperquire version` shows the licensee, so it is not called here.
# Written for the bash 3.2 that ships with macOS; globs (including **) are expanded by zsh.
set -uo pipefail

# Call the CLI by its real path inside the app when it's there: older Homebrew installs put a
# symlink on PATH that the app's wrapper can't follow.
pq="/Applications/PaperQuire.app/Contents/Resources/bin/paperquire"
if [[ ! -x "$pq" ]]; then
  pq=$(command -v paperquire || true)
fi
if [[ -z "$pq" ]]; then
  echo "::error::The paperquire command was not found. The install step should have put it on PATH."
  exit 1
fi

template="${INPUT_TEMPLATE:-minimal-clean}"
outdir="${INPUT_OUTPUT:-output/}"
read -r -a extra <<< "${INPUT_ARGS:-}"

# The CLI renders unknown template IDs with a default instead of failing, so check first.
if [[ "$template" != *.pqt && "$template" != */* ]]; then
  listing=$("$pq" templates </dev/null 2>&1 | sed $'s/\x1b\\[[0-9;]*m//g')
  known=$(awk 'NF >= 2 && $1 ~ /^[a-z0-9-]+$/ {print $1}' <<< "$listing")
  if [[ -z "$known" ]]; then
    echo "::error::Could not list PaperQuire templates. The CLI said:"
    echo "$listing"
    exit 1
  fi
  if ! grep -qx -- "$template" <<< "$known"; then
    echo "::error::Unknown template \"$template\". Available templates: $(echo $known)"
    exit 1
  fi
fi

# Patterns may only contain path and wildcard characters. zsh does the expansion (bash 3.2 has
# no **), and zsh glob qualifiers like *(e:...:) can run commands, so anything else is refused
# and qualifiers are switched off as well.
set -f
for pattern in ${INPUT_FILES}; do
  if [[ ! "$pattern" =~ ^[A-Za-z0-9._/*?@+,=~-]+$ || "$pattern" == -* ]]; then
    echo "::error::Unsupported characters in files pattern \"$pattern\". Use paths with * ? and ** wildcards only."
    exit 1
  fi
done
set +f

files=()
while IFS= read -r f; do
  [[ -n "$f" ]] && files+=("$f")
done < <(zsh -f -c 'setopt null_glob no_bare_glob_qual; for p in ${=1}; do for f in ${~p}; do [[ -f $f ]] && print -r -- $f; done; done' _ "${INPUT_FILES}")
if [ "${#files[@]}" -eq 0 ]; then
  echo "::warning::No Markdown files matched: ${INPUT_FILES}"
  { echo "pdf-files="; echo "count=0"; } >> "$GITHUB_OUTPUT"
  exit 0
fi

# Work out every output path first, so a name clash fails before anything is rendered.
outs=()
seen=""
for f in "${files[@]}"; do
  base=$(basename "$f"); base="${base%.*}"
  out="${outdir%/}/${base}.pdf"
  if grep -qxF -- "$out" <<< "$seen"; then
    echo "::error::Two input files would both be written to $out (one of them is $f). Rename one or render them in separate steps."
    exit 1
  fi
  seen="$seen"$'\n'"$out"
  outs+=("$out")
done

mkdir -p "$outdir"
generated=()
i=0
for f in "${files[@]}"; do
  out="${outs[$i]}"; i=$((i + 1))
  echo "Rendering $f -> $out (template: $template)"
  # A render that hangs fails after RENDER_TIMEOUT seconds instead of holding the job (no
  # coreutils timeout on macOS, so perl's alarm does it).
  perl -e 'alarm shift; exec @ARGV' "${RENDER_TIMEOUT:-300}" \
    "$pq" render "$f" --template "$template" -o "$out" ${extra[@]+"${extra[@]}"} </dev/null
  status=$?
  if [[ $status -eq 142 ]]; then
    echo "::error file=$f::Rendering $f took longer than ${RENDER_TIMEOUT:-300} seconds and was stopped."
    exit 1
  fi
  if [[ $status -ne 0 ]]; then
    echo "::error file=$f::PaperQuire could not render $f. Check the flags in the args input. Without a license the free tier renders up to 3 files per day; pass a Pro license with the license input for more."
    exit 1
  fi
  if [[ "$(head -c 5 "$out" 2>/dev/null)" != "%PDF-" ]]; then
    echo "::error file=$f::Rendering $f did not produce a PDF at $out."
    exit 1
  fi
  generated+=("$out")
done

echo "Rendered ${#generated[@]} PDF(s)."
{
  echo "pdf-files<<PAPERQUIRE_EOF"
  printf '%s\n' "${generated[@]}"
  echo "PAPERQUIRE_EOF"
  echo "count=${#generated[@]}"
} >> "$GITHUB_OUTPUT"
