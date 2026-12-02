#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

VERSION=1.0.0

minikube image build -t task-tracker-backend:$VERSION -f backend/Dockerfile .
minikube image build -t task-tracker-frontend:$VERSION frontend
minikube image build -t task-tracker-prober:$VERSION prober

minikube image ls | grep task-tracker
