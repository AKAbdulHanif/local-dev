# Changelog

All notable changes to the CCF API Helm chart will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Professional Helm chart structure matching industry standards
- PostgreSQL as a Helm subchart dependency
- Comprehensive values.schema.json for validation
- Detailed README.md with configuration tables
- NOTES.txt for post-installation instructions
- Helm test templates for verification
- CI test values for different scenarios
- Health check endpoints configuration
- Autoscaling (HPA) support
- Pod Disruption Budget support
- Network Policy templates
- Security context configuration

### Changed
- Moved environment-specific values to gitops folder
- Reorganized repository structure (charts/ and gitops/ separation)
- Enhanced _helpers.tpl with more template functions

### Removed
- Environment-specific values from chart directory
- Mixed Kustomize configurations

## [0.1.0] - 2024-08-06

### Added
- Initial chart release
- Basic API deployment
- PostgreSQL deployment
- Service configuration
- ConfigMap and Secrets management
- Liveness and Readiness probes
- Resource limits configuration
- Ingress support

[Unreleased]: https://github.com/compliance-framework/ccf-deployments/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/compliance-framework/ccf-deployments/releases/tag/v0.1.0