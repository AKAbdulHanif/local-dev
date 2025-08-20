# CCF API Helm Chart

![Version: 0.1.0](https://img.shields.io/badge/Version-0.1.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: 1.0.0](https://img.shields.io/badge/AppVersion-1.0.0-informational?style=flat-square)

## Description

A Helm chart for deploying the Compliance Configuration Framework (CCF) API service. This chart provides a production-ready deployment of the CCF API with PostgreSQL database support, health monitoring, and various configuration options.

## Prerequisites

- Kubernetes 1.25+
- Helm 3.8+
- PV provisioner support in the underlying infrastructure (if persistence is enabled)

## Installing the Chart

To install the chart with the release name `ccf-api`:

```bash
helm install ccf-api ./charts/ccf-api
```

To install with custom values:

```bash
helm install ccf-api ./charts/ccf-api -f my-values.yaml
```

## Uninstalling the Chart

```bash
helm delete ccf-api
```

## Configuration

The following table lists the configurable parameters of the CCF API chart and their default values.

### Global Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `global.environment` | Environment name (dev/staging/prod) | `dev` |

### API Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `api.replicaCount` | Number of API replicas | `1` |
| `api.image.repository` | API image repository | `api` |
| `api.image.tag` | API image tag | `local` |
| `api.image.pullPolicy` | Image pull policy | `Never` |
| `api.imagePullSecrets` | Image pull secrets | `[]` |
| `api.service.type` | Kubernetes service type | `NodePort` |
| `api.service.port` | Service port | `8080` |
| `api.service.nodePort` | NodePort (if type is NodePort) | `30080` |
| `api.resources.limits.cpu` | CPU limit | `500m` |
| `api.resources.limits.memory` | Memory limit | `512Mi` |
| `api.resources.requests.cpu` | CPU request | `250m` |
| `api.resources.requests.memory` | Memory request | `256Mi` |
| `api.env` | Environment variables | `{}` |
| `api.auth.jwtSecret` | JWT secret for authentication | `""` |
| `api.auth.apiKey` | API key for additional security | `""` |
| `api.livenessProbe.initialDelaySeconds` | Liveness probe initial delay | `30` |
| `api.livenessProbe.periodSeconds` | Liveness probe period | `10` |
| `api.readinessProbe.initialDelaySeconds` | Readiness probe initial delay | `5` |
| `api.readinessProbe.periodSeconds` | Readiness probe period | `5` |

### Database Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `postgresql.enabled` | Enable PostgreSQL subchart | `true` |
| `postgresql.auth.username` | PostgreSQL username | `postgres` |
| `postgresql.auth.password` | PostgreSQL password | `postgres` |
| `postgresql.auth.database` | PostgreSQL database name | `ccf` |
| `postgresql.persistence.enabled` | Enable persistence | `false` |
| `postgresql.persistence.size` | PVC size | `10Gi` |
| `postgresql.ssl.enabled` | Enable SSL | `false` |
| `postgresql.ssl.mode` | SSL mode | `require` |

### Ingress Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `ingress.enabled` | Enable ingress | `false` |
| `ingress.className` | Ingress class name | `""` |
| `ingress.annotations` | Ingress annotations | `{}` |
| `ingress.hosts[0].host` | Hostname | `ccf.local` |
| `ingress.hosts[0].paths[0].path` | Path | `/` |
| `ingress.hosts[0].paths[0].pathType` | Path type | `Prefix` |
| `ingress.tls` | TLS configuration | `[]` |

### Autoscaling Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `autoscaling.enabled` | Enable HPA | `false` |
| `autoscaling.minReplicas` | Minimum replicas | `2` |
| `autoscaling.maxReplicas` | Maximum replicas | `10` |
| `autoscaling.targetCPUUtilizationPercentage` | Target CPU utilization | `80` |

### Security Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `securityContext.runAsNonRoot` | Run as non-root user | `true` |
| `securityContext.runAsUser` | User ID | `1000` |
| `securityContext.fsGroup` | File system group | `1000` |
| `networkPolicy.enabled` | Enable network policy | `false` |
| `podDisruptionBudget.enabled` | Enable PDB | `false` |
| `podDisruptionBudget.minAvailable` | Minimum available pods | `1` |

## Examples

### Development Deployment

```yaml
api:
  replicaCount: 1
  image:
    repository: ghcr.io/compliance-framework/api
    tag: latest
    pullPolicy: IfNotPresent

postgresql:
  persistence:
    enabled: false
  auth:
    password: devpassword
```

### Production Deployment

```yaml
api:
  replicaCount: 3
  image:
    repository: ghcr.io/compliance-framework/api
    tag: v1.0.0
    pullPolicy: IfNotPresent
  resources:
    limits:
      cpu: 1000m
      memory: 1Gi
    requests:
      cpu: 500m
      memory: 512Mi

postgresql:
  persistence:
    enabled: true
    size: 50Gi
  auth:
    password: <use-secret>
  ssl:
    enabled: true
    mode: require

ingress:
  enabled: true
  className: nginx
  hosts:
    - host: api.example.com
      paths:
        - path: /
          pathType: Prefix
  tls:
    - secretName: api-tls
      hosts:
        - api.example.com

autoscaling:
  enabled: true
  minReplicas: 3
  maxReplicas: 10
```

## Health Checks

The API exposes health endpoints that are used by Kubernetes probes:
- `/health` - Liveness probe endpoint
- `/health/ready` - Readiness probe endpoint

## Database Connection

The chart automatically configures the database connection string based on the PostgreSQL subchart values. The connection string is constructed as:

```
host=<release-name>-postgresql user=<username> password=<password> dbname=<database> port=5432 sslmode=<sslmode>
```

## Upgrading

### To 0.2.0

- PostgreSQL is now deployed as a Helm dependency
- Environment-specific values moved to separate repository
- Added values schema validation

## Testing

Run the built-in tests:

```bash
helm test ccf-api
```

## Support

For issues and questions, please open an issue in the [GitHub repository](https://github.com/compliance-framework/ccf-deployments).

## License

This chart is licensed under the MIT License.

## Maintainers

| Name | Email |
|------|-------|
| Sonny TADJER | sonny.tadjer@container-solutions.com |