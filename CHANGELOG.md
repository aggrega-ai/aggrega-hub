# Changelog

This file lists the releases of the Aggrega catalog, each named by the date of its release.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [2026.12.30] - 2026-12-30

### Added

- `core/observability/langfuse` 1.1.0 exports `console` and `worker` for connections to target; on an older compiler pin `core/observability/langfuse:1.0.0`.
- `core/egress-allowlist` 1.2.0 and `core/caller-allowlist` 1.1.0 write a policy per component of a chart; `component:` narrows a range or source.
- Those allowlist versions halt where a controller selector would admit more components than declared; give each component its own selector.

## [2026.12.26] - 2026-12-26

### Added

- Dify's API server and worker share files through an S3-API object store on the `file_storage` connection, which knowledge bases and streamed workflows need.

## [2026.12.18] - 2026-12-18

### Added

- core/ai-agent/dify-reverse-proxy serves a Dify installation on one hostname, routing the console, the APIs and plugin endpoints.
- helm/redis-external reaches an existing Redis server, and Dify's components reach a cache that asks for a password, on Kubernetes.
- Dify's Compose Recipes deliver a cache password; its cloud Recipes refuse one by name, since the container services cannot compose the broker's address.

## [2026.12.17] - 2026-12-17

### Added

- core/ai-agent/aegra runs a graph server for your LangGraph application, with PostgreSQL and an optional Redis, on Kubernetes and Docker Compose.
- core/egress-allowlist admits address ranges for the whole component, with exceptions, such as the internet for a forward proxy.
- Dify's plugin runtime runs several replicas on Kubernetes, sharing installed plugins through an S3-API object store.

### Fixed

- arm/server-app-service 1.2.0 delivers a core/referenced-secret attachment as a Key Vault reference app setting, and halts while infra.overrides.identity_ids is unset.
- terraform/server-app-service 1.2.0 delivers a core/referenced-secret attachment as a Key Vault reference app setting, instead of ignoring it.
- arm/redis-azure-managed 1.1.0 builds a Release that gives the cache no infra.overrides, instead of failing with a template type error.
- Dify's API server on Kubernetes gets the time its first start needs before its liveness check counts.
- Dify's published app links follow the console's address, and plugin endpoint and trigger addresses follow the public base URL, on every target.

## [2026.12.11] - 2026-12-11

### Added

- Terraform Cloud SQL for MySQL 1.0.1 refuses a `user_labels` label Google Cloud rejects, naming it, instead of failing when Terraform applies.

## [2026.12.10] - 2026-12-10

### Fixed

- The Dify server keeps encryption keys and uploads on a volume, admitting 1000 connections; upgrading on Kubernetes, copy `/app/api/storage` over, then delete the old Deployment.
- On Kubernetes, `kubectl apply -R` now creates the ConfigMap of the Dify egress proxy, nginx, Fluent Bit and Fluentd, which a `.conf` file name hid.

## [2026.12.09] - 2026-12-09

### Added

- PostgreSQL and MySQL flexible servers on Azure Resource Manager configure their own backup retention from a backup attachment.
- Shared settings attach on Azure Resource Manager as a key-value in the operator's App Configuration store.
- PostgreSQL flexible servers on Terraform back up into the operator's Data Protection backup vault named by `vault_id`.
- Cloud Run servers on Terraform are published through a load balancer with a managed certificate when they carry public ingress.
- Amazon ECS servers on CloudFormation and Terraform are published on the operator's Application Load Balancer when they carry public ingress.
- Azure Container Apps servers on Azure Resource Manager and Terraform take external ingress at a custom domain when they carry public ingress.
- Referenced secrets reach ECS, Cloud Run and Container Apps containers from Secrets Manager, Secret Manager or Key Vault; no value is written.
- `core/referenced-secret-set` 2.0.0 references an existing AWS Secrets Manager secret through `origin`, and an entry's `value` is optional; its keys become container variable names.
- A secret value reaches a CloudFormation stack as a NoEcho parameter supplied at deploy, never written into the template.
- Shared settings attach on Terraform for Google Cloud as a Parameter Manager parameter in the provider's project.
- PostgreSQL flexible servers on Azure Resource Manager back up into the operator's Data Protection backup vault named by `vault_id`.
- Terraform container Recipes on Cloud Run, ECS and Container Apps take `artifact_env`, and `artifact_files` outside ECS: values and files from their own artifacts.
- Container Recipes on Cloud Run, Amazon ECS and Container Apps deliver a connection's referenced secret from the secret store as the variable `socket_secret_env` names.
- Function tools run on AWS Lambda through Terraform and CloudFormation, reached at the HTTPS front door the operator names in `infra.overrides.host`.
- `OtelCollectorConfig` 2.0.0 delivers the collector's configuration to a Terraform module.
- A Recipe on the cloud container services passes its container's arguments (container_args), maps further ECS ports (additional_ports) and takes TCP ingress on Container Apps (ingress_transport).
- A Container Apps app whose Component declares `infra.min_replicas` scales between it and `infra.max_replicas`, on Terraform and Azure Resource Manager.
- `core/agenta` 2.0.0 runs Agenta v0.132.0 on Kubernetes, its scheduler calling the API and the mobile front end serving as the console.
- `core/ai-agent/agenta-cron` 1.1.0 wires Agenta's scheduler to the API through `api`; `helm/agenta-cron` 1.2.0 calls it there from v0.132.0.
- `agenta-cron` runs Agenta's scheduler on Cloud Run, Amazon ECS and Azure Container Apps from Agenta v0.132.0, its jobs calling the API through `api`.
- `vllm-cloud-run`, `vllm-container-apps` and `vllm-ecs` run vLLM, with a GPU on Cloud Run and Container Apps; ECS runs CPU, needing `infra.engine_version` v0.17.0 or later.
- DocumentDB, Elasticsearch and Flowise run on Amazon ECS through Terraform with their data on an Amazon EFS file system; DocumentDB also through CloudFormation.
- `terraform/ferretdb-ecs` runs the FerretDB proxy on Amazon ECS in front of a `documentdb` store.
- The file-tree tool runs on ECS (EFS), Cloud Run (NFS) and Container Apps (Azure Files); `access_mode` `read_only` mounts read-only, except Container Apps, which halts.
- An Amazon ECS Recipe declaring `volume_mount` mounts an Amazon EFS file system, and the service stops the running task before starting the next.
- Catalog agent frameworks, tools, model servers, gateways and observability products build for Cloud Run, Amazon ECS and Azure Container Apps.
- Hosted model and agent services wire into Releases built for Azure Resource Manager, CloudFormation and Terraform.
- Cloud Run and Container Apps libraries 1.2.0 carry HTTP/2, volume mounts and a TCP ingress's transport; Cloud Run also container arguments and a request timeout.
- Container Apps libraries 1.2.0 run an app or job on the operator's GPU workload profile.
- NGINX gateways on Terraform cap concurrency and copy requests, and Tyk Gateway on Terraform pins the keys it accepts from its upstreams.

### Changed

- Container Apps Recipes on Azure Resource Manager deliver a referenced Key Vault secret at their next pull; set `infra.overrides.identity_ids`, whose first identity reads it.
- The shared Cloud Run, Amazon ECS, Container Apps and OpenTelemetry Collector libraries take 2.x versions; an import floored at `:1.0.0` keeps 1.0.0's output.
- `function-lambda` 2.0.0 on CloudFormation and Terraform renders through the shared Lambda libraries, keeping 1.0.0's parameters and resources.
- `function-lambda` 2.0.0 on CloudFormation and Terraform refuses at `aggrega build` with the same text; `aggrega validate --release` no longer reports those refusals.
- `terraform/public-ingress-native` 1.0.1 binds only on App Service and Container Apps hosts; pin it, not 1.0.0, beside Cloud Run or ECS servers.
- Helm, Compose and AWS backup, shared-settings and secret-set realizations refuse `vault_id`, `configuration_store_id`, a secret set's `origin` and valueless entries by name.
- A Release attaching `core/backup`, `core/shared-config` or `core/referenced-secret-set` at 1.0.0 must map it to a realization version implementing 1.0.0; an unversioned mapping halts.
- `fms-guardrails-orchestrator` and `trustyai-guardrails-gateway` 2.0.0 on Helm and Compose render the same configuration as the Container Apps Recipes; pin 2.0.0.
- `dify-ssrf-proxy` 2.0.0 on Helm and Compose reads its Squid configuration from the shared `DifySsrfProxyConfig` bundle, so one file serves both targets.
- `nemo-guardrails` 2.0.0 on Helm and Compose renders its configuration from the shared `NemoGuardrailsConfig` bundle, so both targets read the same bundle.
- `helm/nginx` and `compose/nginx` 1.1.0 mount NGINX's server configuration as a file instead of writing it at start; the configuration itself is unchanged.
- NGINX gateways on Cloud Run and Container Apps through Terraform now carry core/prompt-injection-shield, forwarding every request to the guard on the guard socket.
- `helm/agenta-api` 1.1.0 turns off Agenta's usage reporting and update check, which run by default from v0.131.1; pin 1.1.0.
- `terraform/agenta-api-cloud-run` 1.0.0 turns off Agenta's usage reporting and update check, which run by default from v0.131.1.
- `terraform/agenta-web-cloud-run` 1.0.0 refuses Agenta v0.132.0 and later, which publish no console image, naming `core/ai-agent/agenta-web-mobile`.
- `helm/fluentd` and `compose/fluentd` 1.1.0 mount their configuration as the file the image starts with, the same one `terraform/fluentd-container-apps` uses; pin 1.1.0.
- cert-manager, External Secrets, OpenBao, Sealed Secrets, etcd, the MariaDB and MySQL operators, MySQL InnoDB Cluster, KEDA and Knative Serving carry `component.aggrega.ai/hosting: self-hosted`.
- The Kong, Kong Enterprise and APISIX store sockets admit only a datastore running as a stateful server; any other target halts at the selector.
- The ai-tool Components other than mcp, Keycloak, DocumentDB and FerretDB carry `component.aggrega.ai/hosting: self-hosted`.
- The Keycloak and FerretDB backend sockets admit only a datastore running as a stateful server; any other target halts at the selector.
- The compose bridge FeatureRecipe is published as `compose/bridge:1.0.1`, named after its catalog path; Manifests mapping `compose/compose-bridge-fr:1.0.0` keep resolving.

### Fixed

- `helm/tyk` 1.1.0 states that Tyk Gateway's control API answers on the gateway's own port and needs the API secret, whose default is a development literal.
- Backup FeatureRecipes on CloudFormation and Terraform refuse a store wired on a versioned backup attachment instead of ignoring it.
- Backup, shared-settings and secret-set realizations on Kubernetes, Compose and AWS implement the newest Feature versions, so imports map unversioned attachments to them again.
- Helm backup FeatureRecipes read a store wired on a versioned backup attachment instead of halting or ignoring it.
- `helm/postgres-cloudnative-pg` 1.1.0 archives through the Barman Cloud plugin for a backup attachment written with a version, such as `core/backup:1.1.0`.
- Own inject-block values holding `${` reach Cloud Run, ECS and Container Apps containers on Terraform as text, from their arguments libraries' 2.0.1.
- Container Apps on Azure Resource Manager deliver a bracketed own inject-block value as text, not an expression, from `ContainerAppParameters` 2.1.0.
- `arm/azure-api-management` 1.2.0 sends the API policy as raw XML, so period-budget and retry-policy attachments deploy; pin it, not 1.1.0.
- `arm/azure-logic-apps` 1.0.1 deploys a workflow whose definition holds a key opening with `[` and closing with `]`; pin it, not 1.0.0.
- Container Apps on Terraform re-apply with no change on a workload-profiles environment once `infra.overrides.workload_profile_name` is `Consumption`.
- Container Apps sizes on Terraform write a whole number of gibibytes as Azure stores it, `1Gi` not `1.0Gi`, so a re-apply plans no change.
- Set `infra.overrides.model_version` to the version Azure assigned so Terraform Azure OpenAI models re-apply with no change, as `azure-openai` and `azure-openai-embedding` 1.0.1 say.
- `arm/azure-documentdb` and `terraform/azure-documentdb` 1.0.1 halt on an administrator login holding anything but Latin letters and digits, which Azure refuses; pin 1.0.1.
- `arm/azure-data-factory` and `terraform/azure-data-factory` 1.0.1 say a first deploy holds no pipeline naming a linked service or dataset; pin 1.0.1.
- `function-lambda` 2.0.0 on Terraform writes an own inject value holding `${` as text, where Terraform refused it as a reference.
- `helm/agenta-migrations` 1.1.0 runs Agenta's migration runner; 1.0.0's Job fails on a module its image lacks. Pin 1.1.0.
- `compose/fluent-bit` and `helm/fluent-bit` 1.1.0 start on the pinned image, reading their configuration from the `FluentBitConfig` bundle; 1.0.0 needed a shell the image lacks. Pin 1.1.0.
- `helm/thanos-store` 1.1.0 writes the Store Gateway's data directory under `/tmp`, where its image's user can create it; 1.0.0 exits at start. Pin 1.1.0.
- `helm/agenta-runner` 1.1.0 makes the Agenta runner reachable by the platform's API on Kubernetes, listening on every pod address; pin 1.1.0, not 1.0.0.
- `helm/agenta-cron` 1.1.0 halts the build by name, because its jobs call a fixed API address no Service answers; 1.0.0 deploys jobs that reach nothing.
- `helm/agenta-web` 1.0.1 refuses Agenta v0.132.0 and later, which publish no console image, naming `core/ai-agent/agenta-web-mobile`; pin 1.0.1.
- `helm/agenta-api` 1.1.0 and `helm/agenta-cron` 1.2.0 expand the development database password in their connection strings when no credential is attached.
- `EcsFargateFragment` 2.0.0 and 2.1.0 and `LambdaFunctionFragment` halt on a sensitive value written as an environment variable.
- `terraform/thanos-store-cloud-run` 1.0.1 publishes only the host, port, protocol and metrics_endpoint the Thanos Store Component declares, not an undeclared `endpoint`.
- A Langflow Release whose `admin_user` is `langflow` now halts: Langflow releases before 1.13.0 delete that never-signed-in administrator, with its projects and flows.
- `terraform/s3-object-store-amazon-s3` 1.1.0 hands S3 a `%{` written in `infra.overrides.policy` as written, without the extra `%` 1.0.0 added.
- `terraform/postgres-cloud-sql` and `terraform/sql-server-cloud-sql` 1.0.1 halt the build on a label outside Google Cloud's label requirements, naming it.
- `terraform/server-ecs` and `terraform/server-cloud-run` 1.3.1 state that Terraform evaluates a `${` in an env value; write a literal one `$${`.
- `helm/tei` and `compose/tei` 1.1.0 install a pinned downloader (`huggingface_hub` 2.6.0, `hf download`); the unpinned install of 1.0.0 no longer finds `huggingface-cli`.
- `core/ai-model/tei` 1.0.1 states that the inherited `context_window` has no effect on this runtime.
- The fifteen ai-agent Component versions that state their licence map to Recipes on Helm, Compose, Azure Resource Manager, CloudFormation and Terraform.
- `terraform/tei-ecs`, `tei-cloud-run` and `tei-container-apps` 1.1.0 implement `core/ai-model/tei` 1.0.1, so a Manifest maps it on Terraform.
- `cloudformation/mariadb-rds` 1.1.0 keeps a snapshot when replacing the instance, as deletion does, and derives its published host from one local.
- `terraform/mariadb-rds-module` and `terraform/mysql-rds-module` 1.1.0 name the vendored DB subnet group input `db_subnet_group_name`; the `subnet_group` override is unchanged.
- `helm/agenta-migrations` 1.0.1 expands the development database password in its connection strings.
- Fifteen Azure Terraform Recipes, such as `terraform/azure-key-vault` 1.0.1 and `terraform/azure-documentdb` 1.0.2, halt on an `infra.overrides.tags` that is not a map of strings.
- `backup-aws-backup` 1.3.0 on CloudFormation and Terraform backs up an Amazon RDS for SQL Server instance, beside PostgreSQL, MySQL and MariaDB.

## [2026.11.27] - 2026-11-27

### Added

- Cloud Run servers and workers on Terraform mount file entries as Secret Manager secret volumes.
- The catalog adds managed MySQL on Azure, Aurora on AWS, AlloyDB and Memorystore for Redis on Google Cloud, and cloud server, task and function Recipes.
- Shared settings attach on Terraform as an AWS Systems Manager parameter or as a key-value in the operator's Azure App Configuration store.
- A manual trigger attaches to Container Apps jobs on Azure Resource Manager: the job deploys without a schedule and starts only by hand.
- Azure API Management on Azure Resource Manager writes token budgets, prompt shields, retries and semantic caching from attached Features into its API policy.
- Public ingress attaches to App Service servers on Terraform and Azure Resource Manager: a custom domain bound with the operator's certificate by `certificate_id`.
- Azure services join the catalog as Components built for Azure Resource Manager and Terraform: Cosmos DB, Service Bus, Key Vault, Front Door and more.
- AWS services join the catalog as Components built for CloudFormation and Terraform: DynamoDB, SQS, EventBridge, Cognito, CloudFront and more.
- Google Cloud services join the catalog as Components built for Terraform: BigQuery, Pub/Sub, Firestore, Cloud KMS and more.
- `core/datastore/sql-server` and `core/network/dns-record` build one Aggregate for Azure, AWS or Google Cloud.

### Changed

- Compute Recipes on Cloud Run, ECS and Container Apps share one body per target; upgrades keep running resources.
- Compute Recipes on the shared bodies keep minor versions although `aggrega lint --pre-publish` rates them major, reading their move into libraries as a removal.
- `terraform/postgres-flexible-server` 1.1.0 turns the Azure Verified Module's telemetry off; set `infra.overrides.enable_telemetry: true` to keep it.
- `terraform/postgres-flexible-server` 1.1.0 halts on an `infra.overrides` key it does not read; remove such keys before upgrading from 1.0.0.
- `manual-trigger` 1.1.0 on Terraform halts on `infra` set on its attachment; `backup-native` 1.1.0 serves `core/backup` 1.1.0 and refuses its `vault_id`.
