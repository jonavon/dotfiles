#!/usr/bin/env bash
#
# Set up (or update) a bare-repository dotfiles checkout in ~/.cfg.
#
#   setup.sh                         start empty dotfiles on this machine
#   setup.sh --remote URL [--private URL] [--branch NAME]
#                                    use existing dotfiles from remotes
#   setup.sh                         (again) update: pull, refresh tools
#
# Options:
#   --remote URL    public dotfiles repository (remote "origin")
#   --private URL   private dotfiles repository (remote "private"); private
#                   branches push here by default
#   --branch NAME   configuration branch to use (default: short hostname)
#   --yes, -y       don't prompt; use defaults
#   --help, -h      show this help
#
# Works from a clone, or piped:  bash <(curl -fsSL .../setup.sh) --remote ...

set -euo pipefail

usage() {
	sed -n '3,/^$/{s/^# \{0,1\}//;p}' "${BASH_SOURCE[0]:-}" 2>/dev/null ||
		echo "usage: setup.sh [--remote URL] [--private URL] [--branch NAME] [--yes]"
}

remote="" private="" branch="" yes=0
while (($#)); do
	case "$1" in
		--remote) remote="${2:?--remote needs a URL}"; shift 2 ;;
		--private) private="${2:?--private needs a URL}"; shift 2 ;;
		--branch) branch="${2:?--branch needs a name}"; shift 2 ;;
		-y | --yes) yes=1; shift ;;
		-h | --help) usage; exit 0 ;;
		*) echo "setup.sh: unknown option '$1'" >&2; usage >&2; exit 2 ;;
	esac
done

CFG="$HOME/.cfg"

# git for the bare dotfiles repository, used by this script.
# Your shell gets the guarded ~/.local/bin/dotfiles wrapper installed below.
dotfiles() {
	git --git-dir="$CFG" --work-tree="$HOME" "$@"
}

# Prompts read from the terminal, so they work when the script is piped.
# With --yes or no terminal, the default is used.
have_tty() {
	((yes == 0)) && { : </dev/tty; } 2>/dev/null
}

# ask PROMPT DEFAULT -> prints the answer
ask() {
	local answer=""
	if have_tty; then
		read -r -p "$1 [$2]: " answer </dev/tty || true
	fi
	echo "${answer:-$2}"
}

# Install a file shipped in .dotfiles/ (e.g. bin/dotfiles) to a target path.
# Uses the copy next to this script, or downloads it when run via curl.
# An existing, different target is kept as <target>.bak.
install_file() {
	local rel="$1" target="$2" src tmp
	src="$(cd "$(dirname "${BASH_SOURCE[0]:-.}")" && pwd)/$rel"
	tmp="$(mktemp)"
	if [ -f "$src" ]; then
		cp "$src" "$tmp"
	else
		curl -fsSL "https://raw.githubusercontent.com/jonavon/dotfiles/main/.dotfiles/$rel" -o "$tmp"
	fi
	mkdir -p "$(dirname "$target")"
	if [ -f "$target" ] && ! cmp -s "$tmp" "$target"; then
		cp "$target" "$target.bak"
		echo "Backed up the old $target to $target.bak"
	fi
	install -m 755 "$tmp" "$target"
	rm -f "$tmp"
	echo "Installed $target"
}

# Make sure commits get a name and email.
ensure_identity() {
	local name email
	git config --global user.email >/dev/null && return 0
	if ! have_tty; then
		echo "Warning: git user.email is not set. Set it with: git config --global user.email you@example.com" >&2
		return 0
	fi
	echo "Git needs your name and email for commits."
	name="$(ask "Name" "$(git config --global user.name || true)")"
	email="$(ask "Email" "")"
	if [ -n "$name" ]; then git config --global user.name "$name"; fi
	if [ -n "$email" ]; then git config --global user.email "$email"; fi
}

# Create the bare repository with settings shared by every setup.
init_repo() {
	git init --quiet --bare "$CFG"
	# Portable stand-in for --initial-branch (git < 2.28).
	dotfiles symbolic-ref HEAD refs/heads/main
	dotfiles config status.showUntrackedFiles no
	dotfiles config clean.requireForce true
	# The 'clean', 'rm' and 'config' guards live in the dotfiles wrapper:
	# git ignores aliases that share a name with a built-in command.
}

# add_remote NAME URL: a remote with normal tracking branches.
# (A plain `git clone --bare` sets no fetch refspec, so nothing would track.)
add_remote() {
	dotfiles remote add "$1" "$2"
	dotfiles config "remote.$1.fetch" "+refs/heads/*:refs/remotes/$1/*"
}

# Commit with an empty tree: the root of a brand-new configuration branch.
empty_commit() {
	dotfiles commit-tree "$(dotfiles hash-object -t tree /dev/null)" -m "Initial commit"
}

# checkout_branch NAME START: point HEAD at NAME (created at START), move any
# files it would overwrite into a backup folder, then write its files to $HOME.
checkout_branch() {
	local name="$1" start="$2" backup f moved=0
	backup="$HOME/.dotfiles/backup/$name-$(date +%Y%m%d-%H%M%S)"
	dotfiles branch --quiet --force "$name" "$start"
	dotfiles symbolic-ref HEAD "refs/heads/$name"
	dotfiles read-tree HEAD # index = branch; files in $HOME untouched so far
	while IFS= read -r -d '' f; do
		if [ -e "$HOME/$f" ] || [ -L "$HOME/$f" ]; then
			mkdir -p "$backup/$(dirname "$f")"
			mv "$HOME/$f" "$backup/$f"
			moved=$((moved + 1))
		fi
	done < <(dotfiles ls-files -z)
	dotfiles checkout-index --all
	((moved == 0)) || echo "Moved $moved existing file(s) to $backup"
	echo "Checked out branch '$name'."
}

# Fresh setup with no remotes: empty main, plus an empty configuration branch.
setup_empty() {
	init_repo
	local root
	root="$(empty_commit)"
	dotfiles update-ref refs/heads/main "$root"
	checkout_branch "$branch" "$root"
}

# Setup from existing remotes.
setup_from_remotes() {
	init_repo
	add_remote origin "$remote"
	[ -z "$private" ] || add_remote private "$private"
	dotfiles fetch --quiet --all

	local from=""
	if [ -n "$private" ] && dotfiles rev-parse --verify --quiet "refs/remotes/private/$branch" >/dev/null; then
		from=private
	elif dotfiles rev-parse --verify --quiet "refs/remotes/origin/$branch" >/dev/null; then
		from=origin
	fi

	if [ -n "$from" ]; then
		checkout_branch "$branch" "$from/$branch"
		dotfiles branch --quiet --set-upstream-to="$from/$branch" "$branch"
		echo "Branch '$branch' tracks $from/$branch."
	else
		echo "Branch '$branch' doesn't exist on the remotes; starting it empty."
		checkout_branch "$branch" "$(empty_commit)"
	fi
	# Private remote given: this branch pushes there by default.
	[ -z "$private" ] || dotfiles config "branch.$branch.pushRemote" private
}

# Existing setup: pull if the branch tracks something.
update_existing() {
	echo "Dotfiles repository is already set up. Updating files..."
	if [ -n "$remote$private$branch" ]; then
		echo "Note: --remote, --private and --branch only apply to a new setup; ignoring them."
	fi
	if dotfiles rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
		dotfiles pull --ff-only
	else
		echo "Branch '$(dotfiles branch --show-current)' has no upstream; skipping pull."
	fi
}

#
# Main
#
if [ -d "$CFG" ]; then
	update_existing
else
	# If a new setup fails partway, remove the partial ~/.cfg so a rerun
	# starts over instead of treating it as an existing setup. Files already
	# moved aside stay in ~/.dotfiles/backup/.
	trap 'echo "Setup failed; removing the partial $CFG." >&2; rm -rf "$CFG"' EXIT
	ensure_identity
	branch="${branch:-$(ask "Configuration branch name" "${HOSTNAME%%.*}")}"
	if [ -n "$remote" ]; then
		setup_from_remotes
	else
		[ -z "$private" ] || { echo "setup.sh: --private needs --remote" >&2; exit 2; }
		setup_empty
	fi
	trap - EXIT
fi

# Install the 'dotfiles' command (also updates it on existing setups)
install_file bin/dotfiles "$HOME/.local/bin/dotfiles"
case ":$PATH:" in
	*":$HOME/.local/bin:"*) ;;
	*) echo "Add ~/.local/bin to your PATH to use the 'dotfiles' command." ;;
esac
if grep -qs "alias dotfiles=" "$HOME/.bashrc"; then
	echo "Note: an old 'alias dotfiles=' in ~/.bashrc hides the new command. Remove it."
fi

# Install the pre-push hook that keeps private branches off public remotes.
install_file hooks/pre-push "$CFG/hooks/pre-push"
if ! dotfiles config --get-all dotfiles.publicUrl >/dev/null; then
	dotfiles config dotfiles.publicUrl 'github\.com[:/]jonavon/dotfiles(\.git)?$'
fi
if ! dotfiles config --get-all dotfiles.publicBranch >/dev/null; then
	dotfiles config dotfiles.publicBranch main
fi
echo "Public remotes match: $(dotfiles config --get-all dotfiles.publicUrl | paste -sd' ' -)"
echo "Branches allowed on public remotes: $(dotfiles config --get-all dotfiles.publicBranch | paste -sd' ' -)"
echo "  Allow another: dotfiles config --add dotfiles.publicBranch <name>"

# Keep sensitive and noisy files out of the repository. Excluded files can't
# be added by accident (`dotfiles add` refuses them without -f). This doesn't
# untrack files a branch already tracks.
excludes=(
	/.gnupg /.ssh /.dotfiles/backup
	/.aws/ /.azure/ /.kube/config /.docker/config.json
	/.netrc /.git-credentials /.config/gh/hosts.yml
	/.password-store/ /.local/share/keyrings/
	/.bash_history /.python_history /.lesshst /.viminfo
	'*.pem' '*.key' .env '.env.*'
	/.config/vlc/
)
mkdir -p "$CFG/info"
touch "$CFG/info/exclude"
for e in "${excludes[@]}"; do
	grep -qxF -- "$e" "$CFG/info/exclude" || echo "$e" >>"$CFG/info/exclude"
done

echo
echo "Done. Start a new shell to pick up changes: exec \$SHELL"
