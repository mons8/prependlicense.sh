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

# A script to remove a specified header from source files in a git repository.
# Version 4.1: Corrected subshell and tail logic.
# Handles all legacy header formats, preserves permissions, and is interactive.
# Requires GNU Coreutils.

set -e
set -o pipefail

# --- Configuration ---
EXCLUDED_FILENAMES=(
    "LICENSE" "COPYING" "UNLICENSE" "PATENTS" "README.md" "README.rst" "CONTRIBUTING.md" "CODE_OF_CONDUCT.md" "SECURITY.md"
    "Makefile" "Dockerfile" "configure" ".env" ".htaccess" ".editorconfig" "CMakeLists.txt" ".gitkeep"
    "package.json" "yarn.lock" "package-lock.json" "composer.json" "composer.lock" "Gemfile" "Gemfile.lock"
    "Pipfile" "Pipfile.lock" "poetry.lock" "pyproject.toml" "pom.xml" "build.gradle" "settings.gradle" "build.xml"
    "go.mod" "go.sum" "Cargo.toml" "Podfile" "Podfile.lock" "Package.swift" "Package.resolved" "mix.exs" "mix.lock"
    "pubspec.yaml" "pubspec.lock" "packages.config"
)
EXCLUDED_EXTENSIONS=(
    "md" "rst" "txt" "json" "xml" "toml" "yaml" "yml" "lock" "csv" "tsv" "sql" "cfg" "ini"
    "sln" "csproj" "vbproj" "fsproj" "xcodeproj" "xcworkspace" "cmake"
    "svg" "eps" "ps" "ttf" "otf" "woff" "woff2"
)

# --- Script Boilerplate ---
usage() {
  echo "Usage: $0 <old_header_file> <target_directory>"
  echo "  <old_header_file>:  Path to the file containing the exact header text to remove."
  echo "  <target_directory>: Path to the root of the git repository."
  exit 1
}
if [[ "$#" -ne 2 ]]; then usage; fi
OLD_HEADER_FILE="$1"
TARGET_DIR="$2"
if [[ ! -f "$OLD_HEADER_FILE" || ! -r "$OLD_HEADER_FILE" ]]; then echo "Error: Old header file '$OLD_HEADER_FILE' not found or is not readable." >&2; exit 1; fi
if [[ ! -d "$TARGET_DIR" ]]; then echo "Error: Target directory '$TARGET_DIR' not found." >&2; exit 1; fi

# --- Core Logic ---
cd "$TARGET_DIR"
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then echo "Error: Target directory '$TARGET_DIR' is not a git repository." >&2; exit 1; fi

# --- Phase 1: Collection ---
echo "Scanning repository for files with the specified header..."
FILES_TO_MODIFY=()
HEADER_LINES=$(wc -l < "$OLD_HEADER_FILE")

# Generate a checksum of the header we're looking for.
HEADER_CHECKSUM=$(sha256sum "$OLD_HEADER_FILE" | awk '{print $1}')

# CORRECTED: Use process substitution to avoid a subshell for the while loop.
while IFS= read -r -d '' file; do
  filename=$(basename -- "$file")
  # --- Multi-stage Exclusion Filter ---
  for excluded_name in "${EXCLUDED_FILENAMES[@]}"; do if [[ "$filename" == "$excluded_name" ]]; then continue 2; fi; done
  extension="${filename##*.}"
  if [[ "$filename" != "$extension" ]]; then
    for excluded_ext in "${EXCLUDED_EXTENSIONS[@]}"; do if [[ "$extension" == "$excluded_ext" ]]; then continue 2; fi; done
  fi
  if ! [[ "$(file -b --mime-type "$file")" =~ ^text/ ]]; then continue; fi

  # --- Detection Logic (Checksum-based) ---
  first_line=$(head -n 1 "$file")
  if [[ "$first_line" == "#!"* ]]; then
    # Check legacy format (header starts on line 2)
    block_checksum=$(tail -n +2 "$file" | head -n "$HEADER_LINES" | sha256sum | awk '{print $1}')
    if [[ "$block_checksum" == "$HEADER_CHECKSUM" ]]; then
      FILES_TO_MODIFY+=("$file")
      continue
    fi
    # Check modern format (header starts on line 3)
    block_checksum=$(tail -n +3 "$file" | head -n "$HEADER_LINES" | sha256sum | awk '{print $1}')
    if [[ "$block_checksum" == "$HEADER_CHECKSUM" ]]; then
      FILES_TO_MODIFY+=("$file")
      continue
    fi
  else
    # Check standard format (header starts on line 1)
    block_checksum=$(head -n "$HEADER_LINES" "$file" | sha256sum | awk '{print $1}')
    if [[ "$block_checksum" == "$HEADER_CHECKSUM" ]]; then
      FILES_TO_MODIFY+=("$file")
    fi
  fi
done < <(git ls-files -z)

# --- Phase 2: Confirmation ---
if [[ ${#FILES_TO_MODIFY[@]} -eq 0 ]]; then echo "No files with the specified header were found."; exit 0; fi
echo -e "\nThe header will be removed from the following ${#FILES_TO_MODIFY[@]} files:"
printf "  - %s\n" "${FILES_TO_MODIFY[@]}"
echo ""
read -p "Proceed with these removals? (y/N) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then echo "Operation cancelled."; exit 1; fi

# --- Phase 3: Execution ---
echo "Removing headers..."
for file in "${FILES_TO_MODIFY[@]}"; do
  echo "Processing: $file"
  TMP_FILE=$(mktemp)
  trap 'rm -f "$TMP_FILE"' EXIT
  chmod --reference="$file" "$TMP_FILE"
  
  # CORRECTED: Removal logic now uses correct tail offsets and preserves content.
  first_line=$(head -n 1 "$file")
  if [[ "$first_line" == "#!"* ]]; then
    block_checksum_L3=$(tail -n +3 "$file" | head -n "$HEADER_LINES" | sha256sum | awk '{print $1}')
    if [[ "$block_checksum_L3" == "$HEADER_CHECKSUM" ]]; then
      echo "  - Removing modern header format (from line 3)."
      { head -n 2 "$file"; tail -n "+$((HEADER_LINES + 3))" "$file"; } > "$TMP_FILE"
    else
      echo "  - Removing legacy header format (from line 2)."
      { head -n 1 "$file"; tail -n "+$((HEADER_LINES + 2))" "$file"; } > "$TMP_FILE"
    fi
  else
    echo "  - Removing standard header format (from line 1)."
    tail -n "+$((HEADER_LINES + 1))" "$file" > "$TMP_FILE"
  fi

  mv "$TMP_FILE" "$file"
  trap - EXIT
done

echo "Done."
