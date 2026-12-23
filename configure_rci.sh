#!/bin/bash
set -euo pipefail

HOME_DIR="/home/$(whoami)"
BASHRC_FILE="$HOME_DIR/.bashrc"
RCI_COMMANDS_DIR="$(realpath "$(dirname "${BASH_SOURCE[0]}")")/commands/rci"

# Check if projects directory exists
if [ ! -d "$HOME_DIR/projects" ]; then
    echo "WARNING: The projects directory does not exist."
    echo "Read the README.md file for instructions on setting up the projects on RCI."
fi

# Make the commands executable
echo "Configuring commands..."
chmod +x "$RCI_COMMANDS_DIR"/*

# Ensure that the commands directory is in the PATH in the .bashrc file
if grep -q "$RCI_COMMANDS_DIR" "$BASHRC_FILE"; then
    echo "Commands directory is already in the PATH."
else
    echo "Adding commands directory to the PATH..."
    echo "export PATH=\$PATH:$RCI_COMMANDS_DIR" >> "$BASHRC_FILE"
    echo "Please restart your terminal session for the changes to take effect."
fi

# Shadow the server-provided rci_load with the fixed rci-load wrapper. It has to
# be a shell function: /usr/local/bin precedes the commands directory in PATH, so
# a file of the same name would never win.
if grep -q "BEGIN rci-load" "$BASHRC_FILE" 2>/dev/null; then
    echo "rci_load wrapper is already installed in the bashrc."
else
    echo "Installing the rci_load wrapper into the bashrc..."
    cat >> "$BASHRC_FILE" <<'BASHRC_BLOCK'

# BEGIN rci-load (managed by rci-config/configure_rci.sh)
# The server script /usr/local/bin/rci_load miscounts running jobs on partitions
# whose name is longer than 9 characters (squeue's default %.9P truncation), so
# JOBS_R reads 0 for e.g. h200extralong. rci-load runs a patched copy of it.
# This shadows the command name with the fix; a function wins over PATH, which
# matters because /usr/local/bin comes earlier in PATH than the commands dir.
# `command rci_load` still runs the untouched server version.
rci_load() {
    if command -v rci-load >/dev/null 2>&1; then
        rci-load "$@"
    else
        command rci_load "$@"
    fi
}
# END rci-load
BASHRC_BLOCK
fi
