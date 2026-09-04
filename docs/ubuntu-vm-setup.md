# Runbook — Ubuntu VM + Docker Engine

Guia de referência para preparar uma VM Ubuntu destinada a projetos pessoais, laboratório e portfólio.

> **Escopo atual:** configuração básica, pequena e compreensível. O objetivo não é transformar a VM em uma plataforma complexa, e sim criar uma base segura e reproduzível.

## Ambiente de referência

Configuração validada originalmente em:

- Oracle Cloud Infrastructure (OCI)
- Ubuntu 24.04 LTS (Noble)
- ARM64 / `aarch64`
- Docker Engine instalado pelo repositório oficial da Docker
- Docker Compose v2
- UFW
- Acesso SSH exclusivamente por chave

O procedimento de instalação do Docker também usa a arquitetura retornada por `dpkg --print-architecture`, portanto funciona sem hard-code para `amd64`/`arm64`, desde que a combinação de Ubuntu e arquitetura seja suportada pela Docker.

---

# 1. Princípios

Para uma VM pequena de portfólio:

1. Instalar somente o necessário.
2. Usar repositórios oficiais.
3. Não expor portas sem necessidade.
4. Desabilitar autenticação SSH por senha.
5. Impedir login SSH direto como `root`.
6. Usar firewall com política `deny incoming`.
7. Limitar o crescimento dos logs dos containers.
8. Evitar ferramentas e camadas adicionais antes de existir uma necessidade real.
9. Automatizar tarefas repetitivas, mas não automatizar cegamente mudanças que podem interromper o acesso remoto.

---

# 2. Atualização inicial

```bash
sudo apt update
sudo apt upgrade -y
```

Se houver atualização de kernel, considere reiniciar:

```bash
sudo reboot
```

Depois reconecte por SSH.

---

# 3. SSH

## 3.1 Usar chave SSH

A VM deve aceitar autenticação por chave pública.

Teste a conexão antes de desabilitar senha:

```bash
ssh ubuntu@IP_DA_VM
```

Ou usando uma chave explicitamente:

```bash
ssh -i ~/.ssh/minha-chave ubuntu@IP_DA_VM
```

No Windows PowerShell:

```powershell
ssh -i C:\Users\USUARIO\.ssh\minha-chave.key ubuntu@IP_DA_VM
```

## 3.2 Configuração recomendada

Antes de alterar SSH, mantenha a sessão atual aberta até confirmar que uma segunda conexão funciona.

As configurações efetivas desejadas são:

```text
permitrootlogin no
pubkeyauthentication yes
passwordauthentication no
```

Para verificar:

```bash
sudo sshd -T | grep -E 'passwordauthentication|permitrootlogin|pubkeyauthentication'
```

Após qualquer alteração na configuração do SSH, valide a sintaxe:

```bash
sudo sshd -t
```

Somente se não houver erro, recarregue o serviço:

```bash
sudo systemctl reload ssh
```

Abra **outra sessão SSH** e confirme que ela funciona antes de fechar a sessão original.

---

# 4. UFW

Configure primeiro as políticas:

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
```

Libere SSH **antes** de ativar o firewall:

```bash
sudo ufw allow OpenSSH
```

Revise:

```bash
sudo ufw show added
```

Ative:

```bash
sudo ufw enable
```

Confira:

```bash
sudo ufw status verbose
```

Estado básico esperado:

```text
Status: active
Default: deny (incoming), allow (outgoing)

22/tcp (OpenSSH) ALLOW IN
```

Não libere `80`, `443`, `5432`, `8080`, etc. até que exista uma necessidade concreta.

---

# 5. Instalação manual do Docker

A forma preferida é instalar pelo **repositório APT oficial da Docker**, em vez do pacote `docker.io` mantido pela distribuição ou do convenience script `get.docker.com`.

## 5.1 Verificar sistema

```bash
cat /etc/os-release
uname -m
dpkg --print-architecture
```

Exemplo da VM original:

```text
Ubuntu 24.04 LTS
aarch64
arm64
```

## 5.2 Remover pacotes conflitantes

```bash
sudo apt remove docker.io docker-compose docker-compose-v2 docker-doc docker-buildx podman-docker containerd runc
```

É normal o APT informar que alguns deles não estão instalados.

## 5.3 Pré-requisitos

```bash
sudo apt update
sudo apt install ca-certificates curl -y
```

## 5.4 Chave oficial

```bash
sudo install -m 0755 -d /etc/apt/keyrings

sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  -o /etc/apt/keyrings/docker.asc

sudo chmod a+r /etc/apt/keyrings/docker.asc
```

## 5.5 Repositório oficial

```bash
sudo tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
```

Atualize:

```bash
sudo apt update
```

## 5.6 Docker Engine + Compose

```bash
sudo apt install \
  docker-ce \
  docker-ce-cli \
  containerd.io \
  docker-buildx-plugin \
  docker-compose-plugin \
  -y
```

O Compose atual é usado assim:

```bash
docker compose
```

e não:

```bash
docker-compose
```

## 5.7 Verificação

```bash
sudo systemctl is-active docker
sudo systemctl is-enabled docker
sudo docker run hello-world
sudo docker version
sudo docker compose version
```

---

# 6. Executar Docker sem `sudo`

Para uma VM pessoal administrada por um único usuário:

```bash
sudo usermod -aG docker "$USER"
```

Saia da sessão:

```bash
exit
```

Reconecte e teste:

```bash
docker ps
```

> **Segurança:** um usuário pertencente ao grupo `docker` possui, na prática, capacidade equivalente a privilégios de `root` sobre a máquina. Não adicione usuários não confiáveis a esse grupo.

---

# 7. Rotação de logs

Por padrão, o Docker usa o driver `json-file`, que pode consumir bastante disco se não houver rotação.

Para uma VM pequena, use o driver `local`.

Arquivo:

```text
/etc/docker/daemon.json
```

Conteúdo:

```json
{
  "log-driver": "local",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
```

Reinicie:

```bash
sudo systemctl restart docker
```

Verifique:

```bash
docker info --format '{{.LoggingDriver}}'
```

Esperado:

```text
local
```

A configuração passa a valer para **containers criados posteriormente**. Containers existentes precisam ser recriados para adotar o novo driver.

---

# 8. Docker e firewall

Existe uma particularidade importante: portas publicadas pelo Docker podem não obedecer ao UFW da forma intuitivamente esperada.

Portanto, a primeira regra é:

> **Não publique uma porta se ela não precisa estar disponível fora da rede Docker.**

## PostgreSQL

Evite:

```yaml
services:
  postgres:
    image: postgres:17
    ports:
      - "5432:5432"
```

Se apenas o backend precisa acessar o banco, não publique a porta:

```yaml
services:
  postgres:
    image: postgres:17
```

O backend pode se conectar usando o nome DNS do serviço dentro da rede Compose:

```text
postgres:5432
```

## Serviço acessível somente pelo host

Quando necessário:

```yaml
ports:
  - "127.0.0.1:8080:8080"
```

Isso é diferente de:

```yaml
ports:
  - "8080:8080"
```

O segundo caso publica por padrão em todas as interfaces do host.

## Política inicial

Externamente, uma arquitetura web típica deverá expor apenas:

```text
22   SSH
80   HTTP
443  HTTPS
```

Serviços internos, normalmente não:

```text
5432 PostgreSQL
6379 Redis
8080 Spring Boot
9090 Prometheus
```

Não desabilite a manipulação de `iptables` do Docker apenas para tentar integrá-lo ao UFW. Isso pode quebrar o networking dos containers.

Configurações avançadas com `DOCKER-USER` podem ser adotadas quando houver uma necessidade concreta.

---

# 9. OCI: segunda camada de rede

Em Oracle Cloud, considere duas camadas distintas:

```text
Internet
   |
OCI VCN / NSG / Security List
   |
UFW + host Linux
   |
Docker
   |
Containers
```

Uma porta deve ser liberada conscientemente nas camadas necessárias.

Evite criar regras amplas antecipadamente.

---

# 10. Organização da VM

Estrutura inicial simples:

```bash
mkdir -p ~/apps ~/infra ~/backups
```

Sugestão:

```text
/home/ubuntu/
├── apps/
│   ├── projeto-a/
│   └── weather-station/
├── infra/
└── backups/
```

Use `~/apps` para os projetos implantados.

Use `~/infra` para arquivos compartilhados de infraestrutura que realmente surgirem com o tempo.

Use `~/backups` apenas se houver uma estratégia definida para backups locais; cópias realmente importantes não devem existir exclusivamente na mesma VM.

---

# 11. Checklist de validação

## Host

```bash
cat /etc/os-release
uname -m
```

## SSH

```bash
sudo sshd -T | grep -E 'passwordauthentication|permitrootlogin|pubkeyauthentication'
```

Esperado:

```text
permitrootlogin no
pubkeyauthentication yes
passwordauthentication no
```

## UFW

```bash
sudo ufw status verbose
```

## Docker

```bash
docker version
docker compose version
docker info --format '{{.LoggingDriver}}'
docker ps
sudo systemctl is-active docker
sudo systemctl is-enabled docker
```

Esperado:

```text
LoggingDriver: local
Docker service: active
Docker service: enabled
```

---

# 12. Script automatizado

O arquivo `install-docker.sh` deste diretório automatiza somente:

- validação básica do Ubuntu;
- remoção de pacotes conflitantes;
- configuração do repositório oficial da Docker;
- instalação do Docker Engine;
- instalação do Compose v2 e Buildx;
- configuração do driver de logs `local`;
- habilitação do serviço;
- inclusão do usuário no grupo `docker`;
- teste com `hello-world`.

Ele **não altera**:

- SSH;
- UFW;
- OCI Security Lists;
- OCI NSGs;
- portas abertas;
- aplicações existentes.

Uso:

```bash
chmod +x install-docker.sh
./install-docker.sh
```

Depois encerre a sessão SSH e conecte novamente para que a associação ao grupo `docker` seja aplicada.

---

# 13. O que não instalar sem necessidade

Para uma VM inicial de portfólio, não há necessidade automática de instalar:

- Portainer;
- Kubernetes;
- Prometheus;
- Grafana;
- Traefik;
- Nginx;
- Caddy;
- Fail2ban;
- Watchtower.

Essas ferramentas podem ser úteis mais tarde, mas devem entrar quando houver um requisito claro.

A complexidade de infraestrutura também possui custo operacional.

---

# 14. Manutenção básica

Periodicamente:

```bash
sudo apt update
sudo apt upgrade
```

Revise containers:

```bash
docker ps -a
```

Revise consumo:

```bash
docker system df
```

Não automatize `docker system prune -a` sem compreender o que será removido.

Para inspecionar espaço do host:

```bash
df -h
```

---

# 15. Referências oficiais

Consulte sempre a documentação atual antes de preparar uma nova VM, pois versões suportadas, pacotes e procedimentos podem mudar:

- Docker Engine — Install Ubuntu: https://docs.docker.com/engine/install/ubuntu/
- Docker — Linux post-installation: https://docs.docker.com/engine/install/linux-postinstall/
- Docker — Logging drivers: https://docs.docker.com/engine/logging/configure/
- Docker — Local logging driver: https://docs.docker.com/engine/logging/drivers/local/
- Docker — Packet filtering and firewalls: https://docs.docker.com/engine/network/packet-filtering-firewalls/

---

## Histórico

- Primeira versão: setembro/2026
- Ambiente original: Oracle Cloud + Ubuntu 24.04 LTS ARM64
