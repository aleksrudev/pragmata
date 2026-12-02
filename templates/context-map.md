# Карта контекстов (Context Map)

## 1. Поддомены и Bounded Contexts
| Bounded Context | Тип (`Core` / `Supporting` / `Generic`) | Ответственность | Базовая спека OpenSpec |
| --- | --- | --- | --- |
| `<Context A>` | `Core` | `<Зона ответственности>` | `openspec/specs/<context-a>/spec.md` |

## 2. Диаграмма связей (Mermaid)

```mermaid
flowchart LR
    A["Context A (Core)"] -->|"Domain Events / Published Language"| B["Context B (Supporting)"]
    B -->|"ACL (Anti-Corruption Layer)"| C["External / Generic"]
```

## 3. Спецификация интеграций
| Upstream | Downstream | Паттерн (`Customer-Supplier` / `ACL` / `Published Language` / `Open Host`) | Контракт / События |
| --- | --- | --- | --- |
| `<Context A>` | `<Context B>` | `<Паттерн>` | `<Описание обмена>` |
