# Dotfiles Management

A dotfiles repository based on an [Atlassian Blog
Post](https://www.atlassian.com/git/tutorials/dotfiles).

This repository has a few differences.

* The `config` alias has been replaced with a `dotfiles` alias to avoid an
  alias name collision.
* The main branch is effectively an empty branch containing this README.md and
  a setup script, `.dotfiles/setup.sh`.
* `dotfiles` is a small wrapper script, not an alias. It disables
  `clean` and makes `rm` untrack only, so you can't delete your home
  directory by accident. (Git ignores aliases named after built-in commands,
  so these guards can't be git aliases.)

## Getting setup

Users should be able to just run the setup script to get started. You accept
the risk if you don't understand what's happening.

### Manual steps

To understand the setup script you can follow the guide in this README.

#### 1. Configure git globally

You should configure git to have your email setup globally.

```
git config --global --edit
```

This will open your `~/.gitconfig` file in your default editor. Create a block
that looks like this.

```
[user]
    name = Papa Smurf
    email = papa@smurfvillage.com
```

#### 2. Setting up the dotfiles repository

We create a bare repository in your home directory under a different name
`.cfg`.

```
git init --bare $HOME/.cfg
```

#### 3. Install the `dotfiles` command

Because the bare repository is named `.cfg`, git will throw an error if you try
to use `git` commands. The `dotfiles` command is git pointed at the bare
repository, with a few guards:

* `dotfiles clean` is refused.
* `dotfiles rm` only untracks a file (`rm --cached`); the file stays in `$HOME`.
* `dotfiles config` always writes to the repository's own config (`--local`).

Install it somewhere on your `PATH`:

```
mkdir -p ~/.local/bin
install -m 755 .dotfiles/bin/dotfiles ~/.local/bin/dotfiles
```

If you used the older `alias dotfiles=...` line in your `.bashrc`, remove it:
the alias hides the command.

The command is effectively `git`, so you can reuse git's bash completion. Add
this to your `.bashrc` after git completion is loaded:

```
__git_complete dotfiles __git_main
```

#### 4. Set local configuration

Use our new `dotfiles` alias to set a local configuration.

```
# Set local Git configuration to not show untracked files
dotfiles config --local status.showUntrackedFiles no
dotfiles config --local clean.requireForce true

# Set sparse checkout (experimental)
dotfiles config --local core.sparseCheckout true
```

#### 5. Setup your configuration branch

The main branch should not have any personal dotfiles. Dotfiles are yours.


##### Change master to main

```
dotfiles branch -m main
```

##### Create an empty branch

```
dotfiles commit --allow-empty -m "Initial commit"
```

##### Create a new branch for your dotfiles

```
dotfiles checkout HEAD -b ${HOME##*/}
```

#### 6. Ignore sensitive files

Ignore your sensitive resources Ignore sensitive files and directories in
.cfg/info/exclude

```
echo "/.gnupg" >> $HOME/.cfg/info/exclude
echo "/.ssh" >> $HOME/.cfg/info/exclude
```

## Usage

When you are setup, you can then use your `dotfiles` alias to manage your configuration like a git repository. It is recommended that you be intentional about what you add.

```
dotfiles add .bashrc .bash_profile
dotfiles commit -m "Add bash configuration"
```

### Push

To push your local commits to a remote repository

```
dotfiles push
```

### Set up on a new machine

If you are past the stage of setting up on a previous machine and you already have a repository just create the same setup here.

```
git clone --bare git@github.com:smurfpapa/dotfiles.git $HOME/.cfg
```

Then install the `dotfiles` command as in step 3.

### Backup current directory

Let's backup what is about to be replaced. First we will create our backup directory and mirror what will be replace into that directory.

```
export DOTFILES_BRANCH="smurfpapa" # match your branch name
export DOTFILES_BACKUP="$HOME/.dotfiles/backup/$DOTFILES_BRANCH"

mkdir -pv $DOTFILES_BACKUP
dotfiles ls-tree -r --name-only $DOTFILES_BRANCH | rsync -aivcP --files-from=- $HOME $DOTFILES_BACKUP/
```

This does not delete the files currently in your directory.

### Archive your dotfiles

Archive your dotfiles for transport

```
dotfiles archive --format=tar.gz -o dotfiles.tar.gz --prefix=$(dotfiles rev-parse --abbrev-ref HEAD)/ HEAD
```

### Pull

When you ready sync your changes, just pull them together.

```
dotfiles pull
```

### Branching

When you want to have separate configurations you can create a branch

```
dotfiles branch fancy
dotfiles checkout fancy
```

### Getting Help

The `dotfiles` alias is just git so you can get help for any command using
`git` or the alias

```
dotfiles help <comand>
```

********

These are just a few examples of how the `dotfiles` alias can be used. Feel
free to fork and contribute.
