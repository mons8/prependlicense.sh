#!/bin/bash

# Copyright (C) 2025 mons8 <115350611+mons8@users.noreply.github.com>
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License along
# with this program. If not, see <https://www.gnu.org/licenses/>.

# A script to prepend a header text to source files in a git repository.
# Requires GNU Coreutils. Preserves permissions. Is interactive.

set -e
set -o pipefail

# --- Configuration ---
EXCLUDED_FILENAMES=(
    "LICENSE" "COPYING" "UNLICENSE" "PATENTS" "README.md" "README.rst" "CONTRIBUTING.md" "CODE_OF_CONDUCT.md" "SECURITY.md"
    "Makefile" "Dockerfile" "configure" ".env" ".htaccess" ".editorconfig" "CMakeLists.txt" ".gitkeep" ".gitignore"
    "package.json" "yarn.lock" "package-lock.json" "composer.json" "composer.lock" "Gemfile" "Gemfile.lock"
    "Pipfile" "Pipfile.lock" "poetry.lock" "pyproject.toml" "pom.xml" "build.gradle" "settings.gradle" "build.xml"
    "go.mod" "go.sum" "Cargo.toml" "Podfile" "Podfile.lock" "Package.swift" "Package.resolved" "mix.exs" "mix.lock"
    "pubspec.yaml" "pubspec.lock" "packages.config"
)
EXCLUDED_EXTENSIONS=(
    "md" "rst" "txt" "json" "xml" "toml" "yaml" "yml" "lock" "csv" "tsv" "sql" "cfg" "ini" "defaults"
    "sln" "csproj" "vbproj" "fsproj" "xcodeproj" "xcworkspace" "cmake"
    "svg" "eps" "ps" "ttf" "otf" "woff" "woff2"
)

# --- Script Boilerplate ---
usage() { # ...
  echo "Usage: $0 <header_file> <target_directory>"
  echo "  <header_file>:      Path to the file containing the text to prepend."
  echo "  <target_directory>: Path to the root of the git repository."
  exit 1
}
if [[ "$#" -ne 2 ]]; then usage; fi
HEADER_FILE="$1"
TARGET_DIR="$2"
SCRIPT_BASENAME=$(basename -- "$0")
if [[ ! -f "$HEADER_FILE" || ! -r "$HEADER_FILE" ]]; then echo "Error: Header file '$HEADER_FILE' not found or is not readable." >&2; exit 1; fi
if [[ ! -d "$TARGET_DIR" ]]; then echo "Error: Target directory '$TARGET_DIR' not found." >&2; exit 1; fi

# --- Core Logic ---
cd "$TARGET_DIR"
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then echo "Error: Target directory '$TARGET_DIR' is not a git repository." >&2; exit 1; fi

# --- Phase 1: Collection ---
echo "Scanning repository for files to update..."
FILES_TO_MODIFY=()
HEADER_LINES=$(wc -l < "$HEADER_FILE")

while IFS= read -r -d '' file; do
  filename=$(basename -- "$file")
  # --- Multi-stage Exclusion Filter ---
  if [[ "$filename" == "$SCRIPT_BASENAME" ]]; then continue; fi
  for excluded_name in "${EXCLUDED_FILENAMES[@]}"; do if [[ "$filename" == "$excluded_name" ]]; then continue 2; fi; done
  extension="${filename##*.}"
  if [[ "$filename" != "$extension" ]]; then
    for excluded_ext in "${EXCLUDED_EXTENSIONS[@]}"; do if [[ "$extension" == "$excluded_ext" ]]; then continue 2; fi; done
  fi
  if ! [[ "$(file -b --mime-type "$file")" =~ ^text/ ]]; then continue; fi

  # --- Idempotency Check (Now Shebang-Aware) ---
  first_line=$(head -n 1 "$file")
  if [[ "$first_line" == "#!"* ]]; then
    # For files with a shebang, check for the header starting on line 2.
    if cmp -s "$HEADER_FILE" <(tail -n +2 "$file" | head -n "$HEADER_LINES"); then
      continue
    fi
  else
    # For all other files, check for the header starting on line 1.
    if cmp -s "$HEADER_FILE" <(head -n "$HEADER_LINES" "$file"); then
      continue
    fi
  fi

  FILES_TO_MODIFY+=("$file")
done < <(git ls-files -z)

# --- Phase 2: Confirmation ---
if [[ ${#FILES_TO_MODIFY[@]} -eq 0 ]]; then echo "No files need modification. Project is already compliant."; exit 0; fi
echo -e "\nThe following ${#FILES_TO_MODIFY[@]} files will be modified:"
printf "  - %s\n" "${FILES_TO_MODIFY[@]}"
echo ""
read -p "Proceed with these changes? (y/N) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then echo "Operation cancelled."; exit 1; fi

# --- Phase 3: Execution ---
echo "Applying header..."
for file in "${FILES_TO_MODIFY[@]}"; do
  echo "Processing: $file"
  TMP_FILE=$(mktemp)
  trap 'rm -f "$TMP_FILE"' EXIT
  
  chmod --reference="$file" "$TMP_FILE"

# --- Core Modification Logic (Stylistically Correct with Separation) ---
  first_line=$(head -n 1 "$file")
  if [[ "$first_line" == "#!"* ]]; then
    echo "  - Shebang detected. Inserting header on line 3 with separation."
    head -n 1 "$file" > "$TMP_FILE"                      # shebang
    echo "" >> "$TMP_FILE"                              # blank line for separation
    cat "$HEADER_FILE" >> "$TMP_FILE"                   # header
    echo "" >> "$TMP_FILE"                              # blank line for separation
    tail -n +2 "$file" >> "$TMP_FILE"                   # rest of original file
  else
    echo "  - Prepending header with separation."
    cat "$HEADER_FILE" > "$TMP_FILE"                    # header
    echo "" >> "$TMP_FILE"                              # blank line for separation
    cat "$file" >> "$TMP_FILE"                          # original file
  fi

  mv "$TMP_FILE" "$file"
  trap - EXIT
done

echo "Done."
