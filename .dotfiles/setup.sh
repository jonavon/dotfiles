#!/bin/bash

set -e

# git for the bare dotfiles repository, used by this script.
# Your shell gets the guarded ~/.local/bin/dotfiles wrapper installed below.
dotfiles() {
	git --git-dir="$HOME/.cfg" --work-tree="$HOME" "$@"
}

# Install the dotfiles wrapper into ~/.local/bin.
install_wrapper() {
	local src target="$HOME/.local/bin/dotfiles"
	src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/bin/dotfiles"
	mkdir -p "$HOME/.local/bin"
	if [ -f "$src" ]; then
		install -m 755 "$src" "$target"
	else
		curl -fsSL https://raw.githubusercontent.com/jonavon/dotfiles/main/.dotfiles/bin/dotfiles -o "$target"
		chmod 755 "$target"
	fi
	echo "Installed $target"
	case ":$PATH:" in
		*":$HOME/.local/bin:"*) ;;
		*) echo "Add ~/.local/bin to your PATH to use the 'dotfiles' command." ;;
	esac
}


# Function to check if the dotfiles repository is already set up
is_repo_setup() {
	if [ -d "$HOME/.cfg" ]; then
		return 0
	else
		return 1
	fi
}


# Check if the dotfiles repository is already set up
if is_repo_setup; then
	echo "Dotfiles repository is already set up. Updating files..."

	# Pull the latest changes from the dotfiles repository
	dotfiles pull
else
	echo "Before we begin; Let's make sure you have your email set"

set +e
	read -t 7 -n 1 -p "Is your email set in git global config (Y/n)?" answer
set -e
	if [[ $answer == [Nn] ]]
		then
			git config --global --edit	
	fi
	echo "Setting up dotfiles repository..."

	# Initialize a bare Git repository for the dotfiles
	git init --bare $HOME/.cfg


	# Set local Git configuration to not show untracked files
	dotfiles config --local status.showUntrackedFiles no

	dotfiles config --local clean.requireForce true

	# Set sparse checkout
	dotfiles config --local core.sparseCheckout true

	# The 'clean', 'rm' and 'config' guards live in the dotfiles wrapper:
	# git ignores aliases that share a name with a built-in command.
	
	dotfiles branch -m main
	
	# Change master to main
	dotfiles branch -m main
	
	# start an empty commit
	# README.md and setup.sh script go on the main branch
	dotfiles commit --allow-empty -m "Initial commit"

	# Create a new branch
set +e
	read -t 30 -p "What branchname do you want to use [${HOME##*/}]?" branch
set -e
	
	dotfiles checkout HEAD -b ${branch:=${HOME##*/}}
	
fi

# Install the 'dotfiles' command (also updates it on existing setups)
install_wrapper
if grep -qs "alias dotfiles=" "$HOME/.bashrc"; then
	echo "Note: an old 'alias dotfiles=' in ~/.bashrc hides the new command. Remove it."
fi

# Ignore sensitive files and directories in .cfg/info/exclude
if ! grep -q "/.gnupg" "$HOME/.cfg/info/exclude"; then
	echo "/.gnupg" >> $HOME/.cfg/info/exclude
fi
if ! grep -q "/.ssh" "$HOME/.cfg/info/exclude"; then
	echo "/.ssh" >> $HOME/.cfg/info/exclude
fi
if ! grep -q "/.dotfiles/backup" "$HOME/.cfg/info/exclude"; then
	echo "/.dotfiles/backup" >> $HOME/.cfg/info/exclude
fi

# Source the updated bashrc
source $HOME/.bashrc

# Additional setup steps
# Add any other setup commands or configurations you need
