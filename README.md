# v5-patch-bot

Coleção de projetos experimentais para iOS. Cada diretório reúne uma variante ou investigação específica. A raiz não define uma versão única para o conjunto.

## Como navegar

| Área | Documentação local |
| --- | --- |
| Interface do Facebook | [Liquid Glass](facebook-liquidglass-probe/README.md) e [diagnóstico do iQFace](iqface-diagnostic/README.md) |
| Variações do Nexus | [Nexus](nexus/README.md), [versão em inglês](nexus-en/README.md) e [variante visível](nexus-en-visible/README.md) |
| Interface do iQFace | [iQFace Enhancer](iqface-enhancer/README.md) |
| Automação | [Definições dos workflows](.github/workflows/) e [histórico de execuções](https://github.com/Lucas25Pedrosa/v5-patch-bot/actions) |

Antes de comparar duas variantes, confira o diretório usado pelo workflow e o commit da execução. Os sufixos `probe`, `test` e `beta` identificam experimentos. Um build concluído confirma a compilação, mas a compatibilidade com uma versão do app precisa ser testada separadamente.

## Como relatar uma regressão

Informe o diretório, a revisão, as versões do iOS e do aplicativo, o comportamento esperado e o observado. Se houver uma versão anterior que funcionava, inclua a revisão para comparação. Remova dados de contas, conversas, certificados e links privados das capturas e dos logs.
