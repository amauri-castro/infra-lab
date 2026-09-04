#!/usr/bin/env bash

set -Eeuo pipefail

# install-docker.sh
#
# Instala Docker Engine usando o repositório APT oficial da Docker
# e aplica um pós-install básico para uma VM Ubuntu.
#
# Este script NÃO altera SSH, UFW ou regras de rede da cloud.

readonly DOCKER_KEYRING="/etc/apt/keyrings/docker.asc"
readonly DOCKER_SOURCE="/etc/apt/sources.list.d/docker.sources"
readonly DOCKER_DAEMON_CONFIG="/etc/docker/daemon.json"

log() {
  printf '\n==> %s\n' "$*"
}

fail() {
  printf '\nERRO: %s\n' "$*" >&2
  exit 1
}

if [[ "${EUID}" -eq 0 ]]; then
  TARGET_USER="${SUDO_USER:-}"
else
  TARGET_USER="${USER}"
fi

[[ -r /etc/os-release ]] || fail "/etc/os-release não encontrado."

# shellcheck disable=SC1091
source /etc/os-release

[[ "${ID:-}" == "ubuntu" ]] || fail "Este script foi preparado para Ubuntu."

ARCH="$(dpkg --print-architecture)"

case "${ARCH}" in
  amd64|arm64)
    ;;
  *)
    fail "Arquitetura '${ARCH}' não contemplada por este runbook. Verifique a documentação oficial da Docker."
    ;;
esac

log "Sistema detectado: ${PRETTY_NAME:-Ubuntu} (${ARCH})"

log "Removendo pacotes que podem conflitar com Docker CE"

CONFLICTING_PACKAGES=(
  docker.io
  docker-compose
  docker-compose-v2
  docker-doc
  docker-buildx
  podman-docker
  containerd
  runc
)

INSTALLED_CONFLICTS=()

for package in "${CONFLICTING_PACKAGES[@]}"; do
  if dpkg-query -W -f='${Status}' "${package}" 2>/dev/null | grep -q "ok installed"; then
    INSTALLED_CONFLICTS+=("${package}")
  fi
done

if ((${#INSTALLED_CONFLICTS[@]} > 0)); then
  sudo apt-get remove -y "${INSTALLED_CONFLICTS[@]}"
else
  echo "Nenhum pacote conflitante instalado."
fi

log "Instalando pré-requisitos"

sudo apt-get update
sudo apt-get install -y ca-certificates curl

log "Configurando chave GPG oficial da Docker"

sudo install -m 0755 -d /etc/apt/keyrings

TMP_KEY="$(mktemp)"
trap 'rm -f "${TMP_KEY}"' EXIT

curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o "${TMP_KEY}"
sudo install -m 0644 "${TMP_KEY}" "${DOCKER_KEYRING}"

log "Configurando repositório oficial da Docker"

CODENAME="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
[[ -n "${CODENAME}" ]] || fail "Não foi possível determinar o codename do Ubuntu."

sudo tee "${DOCKER_SOURCE}" >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${CODENAME}
Components: stable
Architectures: ${ARCH}
Signed-By: ${DOCKER_KEYRING}
EOF

sudo apt-get update

log "Instalando Docker Engine, Buildx e Compose v2"

sudo apt-get install -y \
  docker-ce \
  docker-ce-cli \
  containerd.io \
  docker-buildx-plugin \
  docker-compose-plugin

log "Configurando rotação de logs"

sudo install -m 0755 -d /etc/docker

# Mescla a configuração desejada com daemon.json existente, preservando
# outras opções que possam já estar configuradas.
sudo python3 - "${DOCKER_DAEMON_CONFIG}" <<'PY'
import json
import os
import sys
import tempfile

path = sys.argv[1]

data = {}

if os.path.exists(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except json.JSONDecodeError as exc:
        raise SystemExit(
            f"{path} contém JSON inválido. Corrija o arquivo antes de continuar: {exc}"
        )

data["log-driver"] = "local"
data["log-opts"] = {
    "max-size": "10m",
    "max-file": "3",
}

directory = os.path.dirname(path)
fd, temp_path = tempfile.mkstemp(prefix=".daemon.", suffix=".json", dir=directory)

try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
        f.write("\n")

    os.chmod(temp_path, 0o644)
    os.replace(temp_path, path)
except Exception:
    try:
        os.unlink(temp_path)
    except FileNotFoundError:
        pass
    raise
PY

log "Habilitando e reiniciando Docker"

sudo systemctl enable docker
sudo systemctl restart docker

sudo systemctl is-active --quiet docker || fail "Docker não está ativo."
sudo systemctl is-enabled --quiet docker || fail "Docker não está habilitado no boot."

if [[ -n "${TARGET_USER}" && "${TARGET_USER}" != "root" ]]; then
  log "Adicionando '${TARGET_USER}' ao grupo docker"
  sudo usermod -aG docker "${TARGET_USER}"
else
  echo "Usuário não-root não identificado; grupo docker não foi alterado."
fi

log "Executando teste hello-world"

sudo docker run --rm hello-world

log "Validação"

sudo docker version --format 'Docker Engine: {{.Server.Version}}'
sudo docker compose version
printf 'Logging driver: '
sudo docker info --format '{{.LoggingDriver}}'

cat <<EOF

Docker instalado com sucesso.

IMPORTANTE:
- Este script não alterou SSH, UFW nem regras da Oracle Cloud.
- Se '${TARGET_USER:-seu usuário}' foi adicionado ao grupo docker, encerre esta
  sessão SSH e conecte novamente antes de testar 'docker ps' sem sudo.
- Usuários do grupo docker possuem privilégios equivalentes a root na prática.
- Não publique portas de bancos e serviços internos sem necessidade.

Teste após reconectar:

    docker ps

EOF
