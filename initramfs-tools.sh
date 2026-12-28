#!/usr/bin/env bash
# Shared initramfs detection/rebuild helpers for install.sh and uninstall.sh.
# Source this file; do not execute it directly.

initramfs_die() { printf 'ERROR: %s\n' "$*" >&2; return 1; }
initramfs_log() { printf '\n==> %s\n' "$*"; }

detect_initramfs_tool() {
    local configured=() available=() tool
    if [[ -n "${ELAN2513_INITRAMFS_TOOL:-}" ]]; then
        case "$ELAN2513_INITRAMFS_TOOL" in
            initramfs-tools|dracut|mkinitcpio) ;;
            *) initramfs_die "Unsupported ELAN2513_INITRAMFS_TOOL='$ELAN2513_INITRAMFS_TOOL'." || return 1 ;;
        esac
        command -v "${ELAN2513_INITRAMFS_TOOL/initramfs-tools/update-initramfs}" >/dev/null 2>&1 ||
            { initramfs_die "Requested initramfs tool '$ELAN2513_INITRAMFS_TOOL' is not installed."; return 1; }
        printf '%s\n' "$ELAN2513_INITRAMFS_TOOL"
        return 0
    fi

    # Configuration directories are stronger evidence than an installed binary.
    [[ -x /usr/sbin/update-initramfs || -x /usr/bin/update-initramfs ]] &&
        [[ -d /etc/initramfs-tools ]] && configured+=(initramfs-tools)
    command -v dracut >/dev/null 2>&1 &&
        { [[ -d /etc/dracut.conf.d ]] || [[ -f /etc/dracut.conf ]] || [[ -d /usr/lib/dracut/modules.d ]]; } &&
        configured+=(dracut)
    command -v mkinitcpio >/dev/null 2>&1 &&
        [[ -f /etc/mkinitcpio.conf ]] && configured+=(mkinitcpio)

    if (("${#configured[@]}" == 1)); then
        printf '%s\n' "${configured[0]}"
        return 0
    elif (("${#configured[@]}" > 1)); then
        initramfs_die "Multiple initramfs configurations detected: ${configured[*]}. Set ELAN2513_INITRAMFS_TOOL explicitly to choose one." || return 1
    fi

    command -v update-initramfs >/dev/null 2>&1 && available+=(initramfs-tools)
    command -v dracut >/dev/null 2>&1 && available+=(dracut)
    command -v mkinitcpio >/dev/null 2>&1 && available+=(mkinitcpio)
    if (("${#available[@]}" == 1)); then
        printf '%s\n' "${available[0]}"
        return 0
    fi
    if (("${#available[@]}" == 0)); then
        initramfs_die "No supported initramfs generator found (update-initramfs, dracut, mkinitcpio)." || return 1
    fi
    initramfs_die "Several initramfs generators are installed (${available[*]}), but no active configuration identifies one. Set ELAN2513_INITRAMFS_TOOL explicitly." || return 1
}

rebuild_initramfs() {
    local kver="$1" tool="$2" image=""
    case "$tool" in
        initramfs-tools)
            command -v update-initramfs >/dev/null 2>&1 || { initramfs_die "update-initramfs is unavailable."; return 1; }
            update-initramfs -u -k "$kver"
            image="/boot/initrd.img-$kver"
            ;;
        dracut)
            command -v dracut >/dev/null 2>&1 || { initramfs_die "dracut is unavailable."; return 1; }
            for image in "/boot/initrd.img-$kver" "/boot/initramfs-$kver.img" "/boot/initramfs-$kver"; do
                [[ -e "$image" ]] && break
                image=""
            done
            if [[ -n "$image" ]]; then
                dracut --force "$image" "$kver"
            else
                # Let the host's dracut configuration choose its normal output path.
                dracut --force --kver "$kver"
                for image in "/boot/initrd.img-$kver" "/boot/initramfs-$kver.img" "/boot/initramfs-$kver"; do
                    [[ -s "$image" ]] && break
                    image=""
                done
            fi
            ;;
        mkinitcpio)
            command -v mkinitcpio >/dev/null 2>&1 || { initramfs_die "mkinitcpio is unavailable."; return 1; }
            mkinitcpio -P
            # Presets can produce multiple images; verify at least one non-empty
            # image associated with this kernel version or a configured preset.
            ;;
        *) initramfs_die "Unknown initramfs backend '$tool'."; return 1 ;;
    esac

    if [[ "$tool" != mkinitcpio ]]; then
        [[ -n "$image" && -s "$image" ]] || { initramfs_die "Generator ran, but the expected initramfs image could not be verified for kernel $kver."; return 1; }
        initramfs_log "Verified initramfs: $image"
    else
        [[ -d /boot ]] || { initramfs_die "Cannot verify mkinitcpio output: /boot is missing."; return 1; }
        find /boot -maxdepth 1 -type f -name 'initramfs*.img' -size +0c -print -quit | grep -q . ||
            { initramfs_die "mkinitcpio ran, but no non-empty /boot/initramfs*.img image was found."; return 1; }
        initramfs_log "Verified at least one non-empty mkinitcpio image under /boot."
    fi
}
