# ДЗ 4. Облака

**Артемьев Юлий Вадимович, ПМИ 268.**

Ожидаемая оценка: **8 баллов**. Бонусы за Terraform: **+1 за уровень 6, +1 за уровень 8**.

Проверки выполнены 13 декабря 2026 года, **23:38:43–23:39:07 МСК**.
Полный протокол с ответами серверов и результатами SSH: [evidence/level8.json](evidence/level8.json).
В JSON время записано в UTC; для МСК нужно прибавить три часа.

## Схема

```mermaid
flowchart LR
    client[Клиент] -->|HTTP 80| lb[Application Load Balancer]
    lb -->|HTTP 8080| web1[web-1: 10.244.0.13]
    lb -->|HTTP 8080| web2[web-2: 10.244.0.28]
    admin[Администратор] -->|SSH 22| bastion[Bastion]
    bastion -->|SSH 22 разрешён| web1
    bastion -->|SSH 22 разрешён| web2
    bastion -.->|HTTP 8080 запрещён| web1
    bastion -.->|HTTP 8080 запрещён| web2
    web1 --> nat[NAT для исходящих соединений]
    web2 --> nat
```

## Что создано

| Ресурс | Настройка |
|---|---|
| Облако | Yandex Cloud, аккаунт с активированным стартовым грантом |
| Собственная сеть | `ipr-hw4-yuliy-network`, `enph08gv627md5emptl9` |
| Подсеть серверов | `10.244.0.0/24`, зона `ru-central1-a` |
| Подсеть балансировщика и bastion | `10.244.1.0/24`, зона `ru-central1-a` |
| web-1 | `10.244.0.13`, публичного IP нет |
| web-2 | `10.244.0.28`, публичного IP нет |
| Балансировщик | `51.250.84.108:80`, ID `ds75rbv21rlnt39thsjc` |
| Сервисы | Исходный HTTP-сервер курса на 8081 и HTTP-прокси на 8080 |
| Health checks | `GET /health`, интервал 2 секунды, тайм-аут 1 секунда, пороги 2/2 |

У каждой ВМ 2 vCPU с гарантированной долей 20% и 1 ГБ RAM. У серверов диски HDD по 10 ГБ, у bastion SSD 10 ГБ: это укладывается в квоты гранта на диски в зоне. Исходный [server.py](course/simple_web/server.py) скопирован из шаблона курса без изменений.

## Уровень 6: сеть, подсеть и SSH

Проверки выполнялись с bastion на обе backend-ВМ по SSH с отдельным ключом для этой работы. Команды:

```sh
hostname
ip -brief address
systemctl is-active hw4-web hw4-proxy
```

На первой ВМ получено имя `ipr-hw4-yuliy-web-1`, адрес `10.244.0.13/24` и два статуса `active`. На второй — `ipr-hw4-yuliy-web-2`, адрес `10.244.0.28/24` и два статуса `active`.

Проверку запускал [check_level8_remote.py](scripts/check_level8_remote.py) автоматически через cloud-init на bastion. Вывод попал в настоящий serial log ВМ и был сохранён в JSON, без ключей и токенов. Это также позволяет повторить проверку при отсутствии прямого SSH-доступа с локального компьютера.

## Уровень 8: проверки

| Проверка | Реальный результат |
|---|---|
| Распределение запросов | В 23:38:46 МСК получен `Hello from ipr-hw4-yuliy-web-1`, в 23:38:48 — `Hello from ipr-hw4-yuliy-web-2` |
| Отказ сервиса | В 23:38:55 на web-1 остановлен `hw4-proxy`; после ожидания health checks все 12 запросов вернулись от web-2 |
| Прямое подключение из другой ВМ | Соединения с bastion к `10.244.0.13:8080` и `10.244.0.28:8080` завершились тайм-аутом |
| Публичные адреса backend-ВМ | У обеих ВМ отсутствуют |
| Восстановление | Сервис web-1 запущен обратно; проверка завершилась `SUCCESS`, уровень 8 |

Группа безопасности backend разрешает TCP 8080 только от группы безопасности балансировщика. Bastion может обращаться к TCP 22, но не к 8080. Health checks обращаются к тому же порту 8080. У балансировщика отключён panic mode (`panic_threshold = 0`), чтобы нездоровый backend не получал запросы.

## Как воспроизвести через Terraform

Нужны Terraform и официальный `yc` CLI. Перед запуском следует войти в свой облачный аккаунт командой `yc init`.

```sh
mkdir -p .private
ssh-keygen -t ed25519 -N '' -f .private/id_ed25519
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```

В `terraform/terraform.tfvars` нужно указать свои `cloud_id`, `folder_id` и `admin_cidr` — публичный адрес компьютера с маской `/32`. Ключ для bastion должен оставаться по пути `.private/id_ed25519`; публичный ключ задаётся в `ssh_public_key_path`.

```sh
cd terraform
export YC_TOKEN="$(yc iam create-token)"
terraform init
terraform plan
terraform apply
terraform output
```

После запуска bastion проверка выполняется автоматически. Её вывод можно прочитать командой `yc compute instance get-serial-port-output <ID-bastion> --port 1`. Для повторного запуска проверки подходит пересоздание только учебного bastion:

```sh
terraform apply -replace=yandex_compute_instance.bastion
```

После сохранения доказательств ресурсы удаляются:

```sh
terraform plan -destroy
terraform destroy
```

Конфигурация создаёт только ресурсы этой работы. Облако, платёжный аккаунт и исходная сеть `default` ею не управляются. Файлы ключей, учётные данные, планы и Terraform state исключены через `.gitignore`.

## Источник задания

[Условие и шаблон курса](https://github.com/Nikfilk2030/missing_semester_hse_cs/tree/main/2026/amcs/year_1/hw_4).

Git blob исходного `simple_web/server.py`: `8c99ed621605f992a3456b1fc303004bcbb2d492`.
