# infra-lab

Repositório com scripts e documentação que utilizo para configurar e manter ambientes Linux dos meus projetos pessoais e de portfólio.

O objetivo é manter procedimentos de infraestrutura simples, reproduzíveis e documentados, evitando configurações manuais difíceis de repetir.

## Conteúdo

```text
infra-lab/
├── README.md
├── docs/
│   └── ubuntu-vm-setup.md
└── scripts/
    └── install-docker.sh
```

### `docs/ubuntu-vm-setup.md`

Runbook para preparação básica de uma VM Ubuntu, incluindo:

* atualização inicial do sistema;
* configuração segura de acesso SSH;
* firewall com UFW;
* instalação do Docker Engine pelo repositório oficial;
* Docker Compose v2;
* configuração de rotação de logs;
* cuidados com exposição de portas;
* considerações sobre Docker, UFW e Oracle Cloud;
* checklist de validação.

### `scripts/install-docker.sh`

Script para automatizar a instalação e configuração básica do Docker em Ubuntu.

O script realiza:

* validação do sistema e arquitetura;
* remoção de pacotes conflitantes;
* configuração do repositório oficial da Docker;
* instalação do Docker Engine, Buildx e Compose;
* configuração do driver de logs;
* habilitação do serviço no boot;
* inclusão do usuário no grupo `docker`;
* teste da instalação com `hello-world`.

Por segurança, o script não altera configurações de SSH, firewall ou regras de rede do provedor de cloud.

## Ambiente de referência

Configuração inicialmente validada em:

* Ubuntu 24.04 LTS;
* ARM64;
* Oracle Cloud Infrastructure;
* Docker Engine;
* Docker Compose v2;
* UFW.

## Uso

Para preparar uma VM, sigo o [runbook do Ubuntu](docs/ubuntu-vm-setup.md).

* [Diagnóstico rápido](docs/ubuntu-vm-setup.md#diagnóstico-rápido) para conferir o que voltou depois de um reboot ou investigar um serviço fora do ar.
* [Publicar um projeto](docs/ubuntu-vm-setup.md#15-publicar-um-projeto) para subir a aplicação com Compose, ligar ao Nginx e testar o acesso externo.

Nos exemplos deste repositório, uso endereços e domínios fictícios. Mantenho o inventário da VM separado e deixo as credenciais fora do Git.

Para executar somente a instalação automatizada do Docker:

```bash
chmod +x scripts/install-docker.sh
./scripts/install-docker.sh
```

## Objetivo do projeto

Este repositório faz parte do meu ambiente de estudos e portfólio, com foco em práticas de Linux, Docker, infraestrutura e deploy de aplicações backend/full stack.
