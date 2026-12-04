# Intro

I'm in the process of migrating my daily-driver system configuration to Nix Home Manager. Since I'm learning Nix the hard way, the configuration has evolved quite a bit.

I used the excellent `nix-starter-configs` by Gab Fontes to generate the repository skeleton.

No issues so far.



# Features

- Light and dark themes including the browser, terminal and neovim.



# Keyring

> Outdated. The step below is performed automatically by home manager.

With full disk encryption (LUKS) plus autologin, Home Manager automatically initializes unencrypted `~/.local/share/keyrings/Default_keyring.keyring` and `~/.local/share/keyrings/login.keyring` (replacing encrypted ones if present, while `pam_gnome_keyring` is disabled so PAM logins/screen unlocks never create an encrypted `login.keyring`). Maintaining an unencrypted `login.keyring` ensures tools like `agy` (`go-keyring`) that explicitly query the `login` collection before `default` never trigger a keyring password prompt. Note that this stores keyring credentials unencrypted inside the LUKS-encrypted filesystem.

If you ever need to reset the keyring manually:

```bash
rm -rf ~/.local/share/keyrings
mkdir -p ~/.local/share/keyrings

cat << EOF > ~/.local/share/keyrings/default
Default_keyring
EOF

cat << EOF > ~/.local/share/keyrings/Default_keyring.keyring
[keyring]
display-name=Default keyring
ctime=$(date +%s)
mtime=0
lock-on-idle=false
lock-after=false
EOF

cat << EOF > ~/.local/share/keyrings/login.keyring
[keyring]
display-name=Login
ctime=$(date +%s)
mtime=0
lock-on-idle=false
lock-after=false
EOF
```



# Root-only security boundary

Security parts of the configuration rely on [sops-nix](github:Mic92/sops-nix).
By adding it under the root, we achieve several things:

- Make the settings user-independent.
- Prevent users accidentally update or remove the key.

On a fresh system installation, run:

```bash
sudo install -d -m 0700 -o root -g root /var/lib/sops-nix
sudo install -m 0600 -o root -g root ~/.config/sops/age/keys.txt /var/lib/sops-nix/key.txt
```


# Update system notes

Nixos follows a rolling release model for its unstable channel. To avoid mixing stable and unstable packages, I stick to the unstable channel exclusively and upgrade, and fix the system about once every three months.

This works well for me.



# Screenshots

![Dark1](./screenshots/system-dark1.png)

![Light1](./screenshots/system-light1.png)

![Dark2](./screenshots/system-dark2.png)

![Light2](./screenshots/system-light2.png)

![Dark3](./screenshots/system-dark3.png)

![Light3](./screenshots/system-light3.png)

![Dark4](./screenshots/system-dark4.png)

![Light4](./screenshots/system-light4.png)



# Acknowledgments

Most of the ideas and inspirations were taken from `Omarchy Linux distro`. Without exaggeration, it is a game-changer in the Linux desktop world!

Additional thanks go to `Hyprland` — a beautifully designed Linux WM.



# References

- [homepage](https://github.com/ed7ed/nix-config).

- [nix-starter-configs](https://github.com/Misterio77/nix-starter-configs).

- [omarchy](https://github.com/basecamp/omarchy).
