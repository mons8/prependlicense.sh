### Features

*   **Interactive Confirmation:** Presents a list of files to be modified and requires explicit confirmation (`y`) before writing any changes.
*   **Multi-Stage Filtering:** File discovery uses a cascade of filters:
    1.  Finds all tracked files from `git ls-files`.
    2.  Excludes an hardcoded list of common configuration and metadata filenames (e.g., `Makefile`, `package.json`, `README.md`) and excludes files by a hardcoded list of extensions typically not containing source code (e.g., `.md`, `.json`, `.xml`, `.lock`).
    3.  Finally, uses `file --mime-type` to process only `text/*` files.
*   **Safe & Atomic Operations:**
    *   Changes are written to a temporary file created with `mktemp`. The original file is only replaced by an atomic `mv` operation upon successful completion. This prevents data corruption from interruptions.
    *   `set -e` and `set -o pipefail` ensure the script exits immediately on any error.
    *   File permissions of the original file are meticulously preserved on the modified version using `chmod --reference`.
*   **Shebang-Aware:** Detects `#!...` in scripts and prepends the header on line 2. For other files, it prepends to line 1.
*   **Won't Double-Up:** It's idempotent. The script checks if the header is already in place and skips files that are already compliant.

### Dependencies

*   GNU Coreutils

### How to Use


1.  **Prepare Header File:** Create a file containing the exact text to prepend. This text must already be formatted as a comment for the target languages.

    *Example `header.txt`:*
    ```
    # Copyright (C) 2025 Your Name <your.email@example.com>
    #
    # This program is free software: you can redistribute it and/or modify
    # it under the terms of the GNU General Public License as published by
    # the Free Software Foundation, either version 3 of the License, or
    # (at your option) any later version.
    ```

2.  **Make Script Executable:**
    ```sh
    chmod +x your-script-name.sh
    ```

3.  **Run:**
    ```sh
    ./your-script-name.sh /path/to/your/header.txt /path/to/your/git/repo/root
    ```
    The script will present a list of files and await your confirmation before proceeding.

### Behavior Notes

*   Exclusion lists are hardcoded to top of script. It relies on .gitignore, but as the purpose of that is different it keeps these filters as a second safety net. Inspect the list before!
*   To alter filtering behavior, edit `EXCLUDED_FILENAMES` and `EXCLUDED_EXTENSIONS` arrays directly.

### Licence

GNU GPLv3+
