#!/usr/bin/env bash
#
# setup-nvidia-docker-ubuntu.sh
# Installs NVIDIA GPU drivers on Ubuntu and configures the NVIDIA Container Toolkit for Docker.
#
# Usage:
#   sudo ./setup-nvidia-docker-ubuntu.sh [--reboot | --no-reboot] [--install-docker] [--desktop]
#
# Options:
#   --reboot         Automatically reboot if a new driver was installed (no prompt).
#   --no-reboot      Never reboot automatically (default is to prompt if interactive).
#   --install-docker Install Docker (from Docker’s official apt repo) if it isn't present.
#   --desktop        Use desktop/generic driver channel (no --gpgpu). Default is server/compute (--gpgpu).
#   -h, --help       Show help.
#
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive
IFS=$'\n\t'
trap 'echo "[ERROR] Line $LINENO failed." >&2' ERR

#---------- helpers ----------#
is_root() { [ "${EUID:-$(id -u)}" -eq 0 ]; }
run_root() { if is_root; then "$@"; else sudo -H "$@"; fi; }
have() { command -v "$1" >/dev/null 2>&1; }

prompt_yes() {
  # return 0 for yes, 1 for no; if non-interactive, default to no
  if [ -t 0 ]; then
    read -r -p "$1 [y/N] " ans || true
    [[ "$ans" =~ ^[Yy]$ ]]
  else
    return 1
  fi
}

usage() { sed -n '1,40p' "$0" | sed 's/^    //'; }

REBOOT_MODE="prompt"   # prompt|always|never
INSTALL_DOCKER=0
DRIVER_MODE="gpgpu"   # gpgpu|desktop (default gpgpu per Ubuntu server docs)

while [[ $# -gt 0 ]]; do
  case "$1" in
    --reboot) REBOOT_MODE="always"; shift;;
    --no-reboot) REBOOT_MODE="never"; shift;;
    --install-docker) INSTALL_DOCKER=1; shift;;
    --desktop) DRIVER_MODE="desktop"; shift;;
    -h|--help) usage; exit 0;;
    *) echo "Unknown option: $1" >&2; usage; exit 1;;
  esac
done

#---------- preflight ----------#
if ! is_root; then
  # ensure sudo is available
  have sudo || { echo "Please run as root or install sudo." >&2; exit 1; }
fi

if [ -r /etc/os-release ]; then
  . /etc/os-release
  if [ "${ID:-}" != "ubuntu" ]; then
    echo "This script targets Ubuntu. Detected ID='${ID:-unknown}'." >&2
    exit 1
  fi
else
  echo "Cannot detect OS. Aborting." >&2
  exit 1
fi

echo "[INFO] Ubuntu ${VERSION_CODENAME:-} (${VERSION_ID:-}) detected."

#---------- base packages ----------#
echo "[INFO] Installing base packages..."
run_root apt-get update -y
run_root apt-get install -y --no-install-recommends \
  ca-certificates curl gnupg lsb-release software-properties-common \
  build-essential dkms pciutils

#---------- optional Docker install ----------#
install_docker() {
  if have docker; then
    echo "[INFO] Docker already installed: $(docker --version)"
    return
  fi
  echo "[INFO] Installing Docker from Docker's official apt repository..."
  # Remove conflicting packages per Docker docs
  run_root bash -c 'for pkg in docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc; do apt-get remove -y "$pkg" || true; done'

  run_root apt-get update -y
  run_root apt-get install -y ca-certificates curl gnupg
  run_root install -m 0755 -d /etc/apt/keyrings
  run_root curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  run_root chmod a+r /etc/apt/keyrings/docker.asc
  run_root bash -c 'echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo \"${UBUNTU_CODENAME:-$VERSION_CODENAME}\") stable" > /etc/apt/sources.list.d/docker.list'
  run_root apt-get update -y
  run_root apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  run_root systemctl enable --now docker
  # Add invoking user to docker group if possible
  if [ -n "${SUDO_USER:-}" ] && id -nG "${SUDO_USER}" | grep -qw docker; then
    echo "[INFO] User ${SUDO_USER} already in 'docker' group."
  elif [ -n "${SUDO_USER:-}" ]; then
    echo "[INFO] Adding ${SUDO_USER} to 'docker' group (log out/in to take effect)."
    run_root usermod -aG docker "${SUDO_USER}"
  fi
}
[ $INSTALL_DOCKER -eq 1 ] && install_docker

#---------- NVIDIA driver install ----------#
echo "[INFO] Checking for NVIDIA GPU (optional)..."
if lspci | grep -qi nvidia; then
  echo "[INFO] NVIDIA adapter detected."
else
  echo "[WARN] No NVIDIA adapter detected via lspci; proceeding anyway (cloud images may still need drivers)."
fi

DRIVER_INSTALLED=0
# Detect if an NVIDIA proprietary driver is already present
if dpkg -l | awk '{print $2}' | grep -q '^nvidia-driver-'; then
  echo "[INFO] NVIDIA driver packages appear to be installed already."
else
  echo "[INFO] Installing recommended NVIDIA driver via ubuntu-drivers..."
  run_root apt-get install -y ubuntu-drivers-common
  if [ "$DRIVER_MODE" = "gpgpu" ]; then
    # Server/compute use-case per Ubuntu docs
    if ubuntu-drivers list --gpgpu | grep -q 'nvidia-driver-'; then
      run_root ubuntu-drivers install --gpgpu
      DRIVER_INSTALLED=1
    else
      echo "[WARN] No NVIDIA server/compute driver candidates found via ubuntu-drivers --gpgpu."
    fi
  else
    # Desktop/generic channel
    if ubuntu-drivers list | grep -q 'nvidia-driver-'; then
      run_root ubuntu-drivers install
      DRIVER_INSTALLED=1
    else
      echo "[WARN] No NVIDIA driver candidates found via ubuntu-drivers list."
    fi
  fi
fi

#---------- NVIDIA Container Toolkit ----------#
echo "[INFO] Setting up NVIDIA Container Toolkit APT repo..."
run_root curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | run_root gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
run_root bash -c 'curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
  | sed "s#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g" \
  | tee /etc/apt/sources.list.d/nvidia-container-toolkit.list >/dev/null'
run_root apt-get update -y

echo "[INFO] Installing NVIDIA Container Toolkit..."
run_root apt-get install -y nvidia-container-toolkit

# Configure Docker runtime (if Docker present)
if have docker; then
  echo "[INFO] Configuring NVIDIA runtime for Docker..."
  run_root nvidia-ctk runtime configure --runtime=docker
  run_root systemctl restart docker
else
  echo "[WARN] Docker not detected; toolkit installed but runtime not configured."
  echo "      Re-run with --install-docker or install Docker, then run:"
  echo "        sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker"
fi

#---------- reboot logic ----------#
if [ "$REBOOT_MODE" = "always" ] && [ "$DRIVER_INSTALLED" -eq 1 ]; then
  echo "[INFO] Rebooting now to activate the NVIDIA kernel modules..."
  run_root reboot
elif [ "$REBOOT_MODE" = "prompt" ] && [ "$DRIVER_INSTALLED" -eq 1 ]; then
  if prompt_yes "[INFO] A reboot is recommended to load the NVIDIA driver. Reboot now?"; then
    run_root reboot
  else
    echo "[INFO] Skipping reboot. Please reboot manually before running GPU containers."
  fi
else
  echo "[INFO] Reboot not required or skipped."
fi

if have docker; then
  echo "[INFO] Docker version: $(docker --version)"
fi
