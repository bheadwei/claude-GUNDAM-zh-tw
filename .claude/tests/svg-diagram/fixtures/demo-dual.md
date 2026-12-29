# 範例電商架構

### 5.1 容器圖

![範例電商系統架構](../../../skills/doc-diagrams/example.svg)

<details>
<summary>mermaid 正本（專案地圖讀這段）</summary>

```mermaid
graph TD
    subgraph g1["用戶端"]
        web[Web App]
        admin[管理後台]
    end
    subgraph g2["服務層"]
        gateway[API Gateway]
        svc-a[訂單服務]
        svc-b[會員服務]
        worker[通知服務]
    end
    subgraph g3["資料層"]
        db[(資料庫)]
        cache[(快取)]
        mq[通知佇列]
    end
    subgraph g4["外部系統"]
        pay[金流商]
        mail[寄信服務]
    end
    web -->|下單| gateway
    admin -->|管理訂單| gateway
    gateway -->|訂單請求| svc-a
    gateway -->|會員請求| svc-b
    svc-a -->|讀寫訂單| db
    svc-b -->|讀寫會員| db
    svc-b -->|讀寫點數| cache
    svc-a -->|請款| pay
    svc-a -.->|下單事件| mq
    mq -.->|取出事件| worker
    worker -->|寄信| mail
```

</details>
