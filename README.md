# E-Pharmacy — Microservices Architecture & Cloud-Native DevOps Platform

A full-stack **E-Pharmacy** platform built with **Spring Boot 4 / Spring Cloud**, **React 19 (Vite)**, **MySQL**, **Redis**, **Docker Compose**, **Kubernetes**, **Helm**, **Jenkins**, **ArgoCD GitOps**, **AWS EKS**, and **Terraform** (in progress).

This README documents the entire project journey **from where it started (core Spring Boot services) to everything implemented so far (containerization, caching, rate limiting, Kubernetes, Helm, AWS EKS, CI/CD, and GitOps)**.

DEMO VIDEO LINK

https://lnkd.in/p/d4-hDn4Y

---

## Table of Contents

1. [Project Evolution Timeline (Start to Current State)](#project-evolution-timeline-start-to-current-state)
2. [System Architecture](#system-architecture)
3. [Tech Stack](#tech-stack)
4. [Services, Ports & Databases](#services-ports--databases)
5. [Implemented Features & API Surface](#implemented-features--api-surface)
6. [Security, Inter-Service Communication & Caching](#security-inter-service-communication--caching)
7. [Running the Application](#running-the-application)
   - [Option A: Docker Compose (Recommended Local Setup)](#option-a-docker-compose-recommended-local-setup)
   - [Option B: Running Services Individually (Maven + Vite)](#option-b-running-services-individually-maven--vite)
   - [Option C: Kubernetes (`k8s/` Manifests)](#option-c-kubernetes-k8s-manifests)
   - [Option D: Helm Charts & AWS EKS](#option-d-helm-charts--aws-eks)
8. [CI/CD & GitOps Pipelines](#cicd--gitops-pipelines)
9. [Project Directory Structure](#project-directory-structure)
10. [Known Gaps & Next Steps](#known-gaps--next-steps)

---

## Project Evolution Timeline (Start to Current State)

| Phase | Dates | Branch / Milestone | What Was Implemented |
| :--- | :--- | :--- | :--- |
| **1. Core Domain Services** | Aug 9 – Aug 15, 2026 | `main`, `customer-service`, `medicine-service*`, `cart-service`, `order-service` | Initialized repo and built the foundational services with database-per-service isolation: **User/Customer** (`8081`), **Medicine** (`8082`), **Cart** (`8083`), and **Order** (`8084`), including tiered order discount logic and JWT auth in User Service. |
| **2. Gateway, Discovery & Security** | Aug 15 – Aug 19, 2026 | `main` | Added **Spring Cloud Gateway (WebFlux)** (`8080`), **Netflix Eureka Server** (`8761`), stateless **JWT validation** across all services, and **OpenFeign** clients (`Cart -> Medicine`, `Order -> User/Cart/Medicine`, `User -> Order`). |
| **3. Payments & Validation** | Aug 25 – Aug 28, 2026 | `main` | Built **Payment Service** (`8085`) with saved cards (`CREDIT`/`DEBIT`), balance/CVV/expiry validation, `TXN-<UUID>` transaction tracking, `OrderFeignClient`, Feign `Authorization` header propagation, custom global exception handlers, and DTO validation. |
| **4. React Storefront & Assets** | Aug 26 – Aug 30, 2026 | `main` | Built **`epharmacy-frontend`** (React 19 + Vite + React Router 7 + Axios) with catalog browsing, live search, cart, multi-step checkout, order history/cancellation, order lookup (`/track-order`), profile/addresses/cards, and a pharmacist console (`/admin`). Added static catalog images. |
| **5. Dockerization & Redis** | Aug 31 – Sep 4, 2026 | `main` | Added multi-stage non-root **Dockerfiles** for every service and **`docker-compose.yaml`** (14 containers including 5 MySQL 8.0 instances). Integrated **Redis** for response caching (`medicine`, `cart`, `order`) and gateway **RequestRateLimiter** (`ipKeyResolver` & `userKeyResolver`). |
| **6. Testing Profile & Jenkins CI** | Sep 3 – Sep 4, 2026 | `main` | Added isolated **`test` Spring profiles** (`application-test.yaml` with H2 in-memory DB, Eureka/Redis disabled, `TestCacheConfiguration` `NoOpCacheManager`) and initial **`Jenkinsfile`** (`jenkinsfile.backup`) to test all 7 Java services and push images to Docker Hub. |
| **7. Kubernetes & Reverse Proxy** | Sep 10, 2026 | `main` | Added **`k8s/`** manifests (Namespace, ConfigMaps, Secrets, Deployments, Services, MySQL + `init.sql`, Redis, TLS Ingress) and switched the frontend to single-origin **`/api` Nginx reverse proxying** (`nginx.conf.template`), removing browser CORS/port issues. |
| **8. Helm, AWS EKS & SonarQube** | Sep 27 – Nov 18, 2026 | `main`, `Vinay-Acharya-hhp-patch-1` | Packaged charts in **`helm/epharmacy`** (full stack) and **`helm/epharmacy-aws`** (EKS workloads for managed RDS/ElastiCache + ALB/CloudFront), added EKS cluster/IAM scripts (`ekscreate.sh`, `helm/create-eks.sh`), SonarQube config (`sonar-project.properties`), and **`jenkinsfile.aws`** pushing to AWS ECR + updating `aws-gitops`. |
| **9. UI/UX Overhaul, ArgoCD & Terraform** | Nov 28 – Dec 3, 2026 | `main` | Redesigned frontend UI/UX CSS across all pages/components, segmented frontend/backend Docker networks, added **ArgoCD GitOps** (`argocd.yaml`, `argocd-script.sh`), and added **`terraform`** reference for IaC provisioning. |

---

## System Architecture

### Runtime Request & Microservice Flow

```mermaid
flowchart LR
    Browser["Browser (React 19 SPA)"] -->|"/ & /api/*"| Nginx["epharmacy-frontend - Nginx (:5173 -> :80)"]
    Nginx -->|"/api/* proxy_pass"| GW["API Gateway (:8080) - StripPrefix=1 & RateLimiter"]
    GW -->|"Eureka lb://"| Eureka["Eureka Server (:8761)"]

    GW -->|"/customer/**"| User["user-service (:8081)"]
    GW -->|"/medicine/**"| Med["medicine-service (:8082)"]
    GW -->|"/cart/**"| Cart["cart-service (:8083)"]
    GW -->|"/order/**"| Order["order-service (:8084)"]
    GW -->|"/payment/**"| Pay["payment-service (:8085)"]

    Cart -.->|"OpenFeign"| Med
    Order -.->|"OpenFeign + JWT"| User
    Order -.->|"OpenFeign + JWT"| Cart
    Order -.->|"OpenFeign + JWT"| Med
    Pay -.->|"OpenFeign + JWT"| Order
    User -.->|"OpenFeign"| Order

    User --> DB1[("MySQL: customer_db (:3307)")]
    Med --> DB2[("MySQL: medicine_db (:3308)")]
    Cart --> DB3[("MySQL: cart_db (:3309)")]
    Order --> DB4[("MySQL: order_db (:3310)")]
    Pay --> DB5[("MySQL: payment_db (:3311)")]

    GW --> Redis[("Redis (:6379)")]
    Med --> Redis
    Cart --> Redis
    Order --> Redis
```

### CI/CD & AWS GitOps Deployment Pipeline

```mermaid
flowchart LR
    Dev["Developer Push (main)"] --> Jenkins["Jenkins Pipeline (jenkinsfile.aws / Jenkinsfile)"]
    Jenkins -->|"mvn clean verify -Dspring.profiles.active=test"| Tests["Unit & Context Tests (H2)"]
    Tests --> Docker["Multi-Stage Docker Build (linux/amd64)"]
    Docker --> ECR["AWS ECR (ap-south-1) / Docker Hub"]
    Jenkins -->|"yq tag update"| GitOps["GitOps Repo (Vinay-Acharya-hhp/aws-gitops)"]
    GitOps -->|"Automated Sync (prune + selfHeal)"| ArgoCD["ArgoCD"]
    ArgoCD --> EKS["AWS EKS Cluster (epharmacy) - ALB + RDS + ElastiCache"]
```

---

## Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **Backend** | Java 17, Spring Boot 4.1.0, Spring Cloud 2025.1.2, Spring Web / WebFlux, Spring Data JPA, Spring Security, OpenFeign, ModelMapper 3.2.0, Lombok, JJWT 0.12.6 |
| **Service Discovery & Gateway** | Spring Cloud Netflix Eureka, Spring Cloud Gateway Server WebFlux |
| **Data & Caching** | MySQL 8.0 (database-per-service), Redis (`spring-boot-starter-data-redis` / `reactive`), H2 (CI test profile) |
| **Frontend** | React 19.2, Vite 8.2, React Router DOM 7.18, Axios 1.19, Oxlint, Nginx 1.27 Alpine |
| **Containers & Orchestration** | Docker (multi-stage non-root builds), Docker Compose, Kubernetes, Helm v2 (`epharmacy`, `epharmacy-aws`) |
| **Cloud, CI/CD & GitOps** | AWS EKS (`eksctl`, AWS Load Balancer Controller, EBS CSI Driver), AWS ECR, Jenkins, SonarQube, ArgoCD, Terraform (`terraform` gitlink) |

---

## Services, Ports & Databases

| Component | Directory | Port | Database / Store | Responsibility |
| :--- | :--- | :--- | :--- | :--- |
| **Eureka Server** | `pharmacy-eureka-server` | `8761` | Caffeine cache | Service registry and discovery |
| **API Gateway** | `pharmacy-api-gateway-service` | `8080` | Redis (`6379`) | Single API entry point, `lb://` routing (`StripPrefix=1`), Redis token-bucket rate limiting |
| **User Service** | `pharmacy-user-service` | `8081` | `customer_db` (Host `3307`) | Registration, BCrypt login, JWT issuance, profile, password change, addresses |
| **Medicine Service** | `pharmacy-medicine-service` | `8082` | `medicine_db` (Host `3308`) | Paginated catalog, search, category filtering, stock management, static product images |
| **Cart Service** | `pharmacy-cart-service` | `8083` | `cart_db` (Host `3309`) | Per-customer shopping cart (`add`, `get`, `update`, `delete`, `clear`) |
| **Order Service** | `pharmacy-order-service` | `8084` | `order_db` (Host `3310`) | Order placement, tiered discounts, order history, cancellation, public order lookup |
| **Payment Service** | `pharmacy-payment-service` | `8085` | `payment_db` (Host `3311`) | Saved cards management, balance/CVV/expiry verification, order payment (`TXN-<UUID>`) |
| **Frontend Web** | `epharmacy-frontend` | `5173` (`80` in container) | — | React SPA served by Nginx with `/api/` reverse proxy to `api-gateway` |
| **Redis** | — | `6379` | In-memory | Gateway rate limiting + response caching for Medicine, Cart, and Order services |

---

## Implemented Features & API Surface

All frontend calls go through the Nginx `/api` proxy (or `VITE_GATEWAY_URL`) to the API Gateway, which strips the `/api` prefix and routes by path:

### Backend REST Endpoints

| Service | Gateway Route | Endpoints Implemented | Auth Required |
| :--- | :--- | :--- | :--- |
| **User** | `/api/customer/**` | `POST /customer/register`, `POST /customer/login` | Public (rate-limited: 3 req/s, burst 5) |
| **User** | `/api/customer/**` | `GET /customer/profile`, `PUT /customer/update-profile`, `PUT /customer/change-password`, `GET /customer/view-address`, `POST /customer/add-address`, `GET /customer/getaddress/{addressId}` | JWT Bearer |
| **Medicine** | `/api/medicine/**` | `GET /medicine/get-all/{pagenumber}`, `GET /medicine/get-category/{category}/{pagenumber}`, `GET /medicine/getbyid/{medicineId}`, `GET /medicine/serach/{medicineName}/{pagenumber}`, `POST /medicine/add-medicine`, `PUT /medicine/update-stock/{medicineId}` | Open (`permitAll` on service; gateway rate-limited: 5 req/s, burst 10) |
| **Cart** | `/api/cart/**` | `POST /cart/addcart/{medicineId}`, `GET /cart/getcart`, `PUT /cart/updatecart/{medicineId}`, `DELETE /cart/deletecart/{medicineId}`, `DELETE /cart/deleteallcart` | JWT Bearer (rate-limited: 3 req/s, burst 5) |
| **Order** | `/api/order/**` | `POST /order/place-order` (also `/placeorder`), `GET /order/view-order/customer/{customerId}`, `PUT /order/cancel-order/{orderId}`, `PUT /order/{orderId}/payment-success`, `GET /order/getorderid/{orderId}` | JWT Bearer (rate-limited: 3 req/s, burst 5) |
| **Payment** | `/api/payment/**` | `POST /payment/pay`, `POST /payment/card/addcard`, `GET /payment/getcards` | JWT Bearer (rate-limited: 3 req/s, burst 5) |

### Frontend Pages (`epharmacy-frontend`)

- **Catalog (`/`)**: Paginated medicine grid, category chip filters, and live suggestion `SearchBar`.
- **Medicine Detail (`/medicine/:id`)**: Stock status, pricing/discounts, and add-to-cart flow.
- **Auth (`/login`, `/register`)**: Registration (`dd-MM-yyyy` date conversion), JWT `localStorage` persistence, and automatic `401`/`403` session-expiry redirect.
- **Cart & Checkout (`/cart`, `/checkout`)**: Quantity updates, delivery address selection/creation, saved card selection/top-up, order placement, and CVV payment confirmation.
- **Orders & Tracking (`/orders`, `/track-order`, `/track-order/:orderId`)**: Order history, `PROCESSING` order cancellation, and direct order lookup.
- **Account (`/profile`, `/addresses`, `/cards`)**: Customer profile editing, password change, address book, and saved payment cards.
- **Pharmacist Console (`/admin`)**: Add new medicines with bundled static catalog photos and manually adjust stock.

---

## Security, Inter-Service Communication & Caching

- **Stateless JWT Authentication**: `pharmacy-user-service` signs HS256 JWTs (`id` claim + email subject, 1-hour expiry) using a Base64-encoded `JWT_SECRET`. All resource services validate the `Authorization: Bearer <token>` header independently via `JWTFilter` + `JWTService`.
- **Feign Context Propagation**: `pharmacy-order-service` and `pharmacy-payment-service` define `FeignClientConfig` `RequestInterceptor` beans to forward the incoming `Authorization` header on downstream OpenFeign calls.
- **Redis Caching (`@Profile("!test")`)**:
  - **Medicine Service**: Caches `medicinePages`, `medicineCatogary`, `medicinesbyid`, and `medicinesearch` with 10m TTL and evicts listing/search caches on `addMedicine`.
  - **Cart Service**: Caches `cartbycustomerId` per customer and evicts on add/update/delete/clear.
  - **Order Service**: Caches `orderbycustomerId` per customer and evicts on `placeorder`, `paymentSuccess`, and `getidamount`.
- **Gateway Rate Limiting**: Uses Spring Cloud Gateway's Redis `RequestRateLimiter` with `ipKeyResolver` (extracting the client IP from `X-Forwarded-For` behind CloudFront/ALB) on auth/medicine routes and `@Primary` `userKeyResolver` (principal name with IP fallback) on cart/order/payment routes.
- **Single-Origin Reverse Proxy**: `epharmacy-frontend/nginx.conf.template` dynamically substitutes `${GATEWAY_UPSTREAM}` and `${RESOLVER}` at container startup via `envsubst`, allowing the identical image to run in Docker Compose (`api-gateway:8080`, `127.0.0.11`) and Kubernetes (`api-gateway-service.epharmacy.svc.cluster.local:8080`, `10.96.0.10`).

---

## Running the Application

### Option A: Docker Compose (Recommended Local Setup)

`docker-compose.yaml` starts all 14 containers across isolated `epharmacy-backend` and `epharmacy-frontend` networks, with healthchecks on Eureka, Redis, and all 5 MySQL databases.

1. Create a `.env` file in the repository root:

```dotenv
DOCKER_USERNAME=vinayacharya07
MYSQL_ROOT_PASSWORD=root

USER_DB_NAME=customer_db
USER_DB_USER=root
USER_DB_PASSWORD=root

MEDICINE_DB_NAME=medicine_db
MEDICINE_DB_USER=root
MEDICINE_DB_PASSWORD=root

CART_DB_NAME=cart_db
CART_DB_USER=root
CART_DB_PASSWORD=root

ORDER_DB_NAME=order_db
ORDER_DB_USER=root
ORDER_DB_PASSWORD=root

PAYMENT_DB_NAME=payment_db
PAYMENT_DB_USER=root
PAYMENT_DB_PASSWORD=root

REDIS_HOST=redis
REDIS_PORT=6379

# Base64-encoded 256-bit+ secret shared across all services
JWT_SECRET=YEfa5b24N2ILGw1stBVt3277MuNY2Ajr58VOYWGeG7Y=
CORS_ALLOWED_ORIGINS=http://localhost:5173
```

2. Build and start the stack:

```bash
docker compose up --build
```

3. Access the services:
   - **Frontend Storefront**: `http://localhost:5173`
   - **API Gateway**: `http://localhost:8080`
   - **Eureka Dashboard**: `http://localhost:8761`

---

### Option B: Running Services Individually (Maven + Vite)

Every service's `application.yaml` reads placeholders `${DB_URL}`, `${DB_USERNAME}`, `${DB_PASSWORD}`, `${EUREKA}`, `${JWT_SECRET}`, `${REDIS_HOST}`, `${REDIS_PORT}`, and `${CORS_ALLOWED_ORIGINS}`.

1. Start local **MySQL 8** and **Redis** (`6379`), and create the 5 databases (`customer_db`, `medicine_db`, `cart_db`, `order_db`, `payment_db`).
2. Start **Eureka** first:

```bash
cd pharmacy-eureka-server && ./mvnw spring-boot:run
```

3. Export shared environment variables in each terminal and launch the remaining backend services:

```bash
export EUREKA=http://localhost:8761/eureka/
export REDIS_HOST=localhost
export REDIS_PORT=6379
export DB_USERNAME=root
export DB_PASSWORD=root
export JWT_SECRET=YEfa5b24N2ILGw1stBVt3277MuNY2Ajr58VOYWGeG7Y=
export CORS_ALLOWED_ORIGINS=http://localhost:5173

cd pharmacy-api-gateway-service && ./mvnw spring-boot:run
cd pharmacy-user-service        && DB_URL=jdbc:mysql://localhost:3306/customer_db ./mvnw spring-boot:run
cd pharmacy-medicine-service    && DB_URL=jdbc:mysql://localhost:3306/medicine_db ./mvnw spring-boot:run
cd pharmacy-cart-service        && DB_URL=jdbc:mysql://localhost:3306/cart_db ./mvnw spring-boot:run
cd pharmacy-order-service       && DB_URL=jdbc:mysql://localhost:3306/order_db ./mvnw spring-boot:run
cd pharmacy-payment-service     && DB_URL=jdbc:mysql://localhost:3306/payment_db ./mvnw spring-boot:run
```

4. Start the **React Frontend** (set `VITE_GATEWAY_URL=http://localhost:8080/api` in `epharmacy-frontend/.env` so requests match the API Gateway's `/api/**` routes; note that `.env.example` omits the `/api` suffix):

```bash
cd epharmacy-frontend
npm install
npm run dev
```

#### Running CI Unit Tests Locally

```bash
cd pharmacy-user-service
./mvnw clean test -Dspring.profiles.active=test
```

The `test` profile uses H2 in-memory storage, disables Eureka discovery, excludes Redis auto-configuration, and uses a `NoOpCacheManager` (`TestCacheConfiguration`).

---

### Option C: Kubernetes (`k8s/` Manifests)

Raw Kubernetes manifests live under `k8s/` (for Minikube / local K8s with Nginx Ingress):

```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/mysql/mysql.yaml
kubectl apply -f k8s/redis/redis.yaml
kubectl apply -f k8s/eureka/
./kub.sh
kubectl apply -f k8s/ingress/ingress.yaml
```

- `k8s/mysql/init.sql` creates all 5 databases on a shared MySQL Stateful/PVC deployment while per-service DB `ClusterIP` Services (`user-db`, `medicine-db`, `cart-db`, `order-db`, `payment-db`) route to `app: mysql`.
- `k8s/ingress/ingress.yaml` configures TLS (`epharmacy-tls-secret`) for `epharmacy.local` routing `/api(/|$)(.*)` to `api-gateway-service` and `/` to `web-service`.

---

### Option D: Helm Charts & AWS EKS

Two Helm charts are maintained:

1. **Full In-Cluster Chart (`helm/epharmacy`)**: Deploys Eureka, Gateway, all 5 API services, MySQL, Redis, Nginx web frontend, and Nginx Ingress.

```bash
helm lint helm/epharmacy
helm upgrade --install epharmacy helm/epharmacy -n epharmacy --create-namespace
```

2. **AWS EKS Production Chart (`helm/epharmacy-aws`)**: Designed for EKS (`cluster.yaml` — Kubernetes `1.35` in `ap-south-1` on `m7i-flex.large` private node groups) where MySQL (RDS), Redis (ElastiCache), and Web (S3/CloudFront) run outside the cluster:
   - `ekscreate.sh` & `helm/create-eks.sh`: Automate `eksctl` cluster creation, OIDC provider association, **AWS Load Balancer Controller** (IRSA), **AWS EBS CSI Driver** (Pod Identity), and chart installation.
   - `helm/epharmacy-aws/templates/workloads.yaml`: Deploys the 7 Java microservices pulling images from AWS ECR with `-XX:MaxRAMPercentage=70`, memory/CPU limits, and externalized `epharmacy-config` / `epharmacy-secrets`.
   - `helm/epharmacy-aws/extras/ingress.yaml`: Provisions an internet-facing **AWS ALB** forwarding `/api` to `api-gateway-service`.

---

## CI/CD & GitOps Pipelines

| File | Registry / Target | Pipeline Flow |
| :--- | :--- | :--- |
| **`jenkinsfile.backup`** | Docker Hub (`vinayacharya07/*`) | Checkout -> inject `.env` -> run `./mvnw clean test -Dspring.profiles.active=test` across all 7 Java services -> `docker compose build` -> push all 8 images (`eureka`, `user-api`, `medicine-api`, `cart-api`, `order-api`, `payment-api`, `api-gateway`, `web`). |
| **`Jenkinsfile`** | AWS ECR (`epharmacy/user`) | Checkout -> Maven `verify -Dspring.profiles.active=test` -> build `linux/amd64` Docker image -> ECR login & push (`BUILD_NUMBER` tag). |
| **`jenkinsfile.aws`** | AWS ECR (`epharmacy-tf/user`) + GitOps | Triggered via `githubPush()` -> Java 21 Maven `verify` (`test` profile) -> Docker build & push to ECR -> clone `Vinay-Acharya-hhp/aws-gitops.git`, update `.services["user-service"].tag` with `yq`, and push commit. |
| **`argocd.yaml` / `argocd-script.sh`** | EKS (`epharmacy` namespace) | Installs ArgoCD and configures an automated Application watching `Vinay-Acharya-hhp/aws-gitops.git` (`values.yaml`) with `prune: true` and `selfHeal: true`. |
| **`sonar-project.properties`** | SonarQube (`pharmacy-medicine-service`) | Static code analysis configuration (`medicine-service`). |

---

## Project Directory Structure

```text
E-Pharmacy/
├── pharmacy-eureka-server/        # Netflix Eureka service registry (8761)
├── pharmacy-api-gateway-service/  # WebFlux API Gateway, routes & Redis rate limiter (8080)
├── pharmacy-user-service/         # Customer auth, JWT issuing, profile & addresses (8081)
├── pharmacy-medicine-service/     # Medicine catalog, search, Redis cache & Sonar config (8082)
├── pharmacy-cart-service/         # Shopping cart, OpenFeign -> medicine, Redis cache (8083)
├── pharmacy-order-service/        # Orders, discounts, OpenFeign -> user/cart/med, Redis cache (8084)
├── pharmacy-payment-service/      # Cards & payments, OpenFeign -> order (8085)
├── epharmacy-frontend/            # React 19 + Vite SPA + Nginx reverse-proxy container (5173/80)
├── k8s/                           # Raw Kubernetes manifests (Deployments, ConfigMaps, Secrets, TLS Ingress)
├── helm/
│   ├── epharmacy/                 # Complete in-cluster Helm chart (with MySQL, Redis, Web, Nginx Ingress)
│   ├── epharmacy-aws/             # EKS Helm chart (Java services + ALB Ingress + EKS/IAM scripts)
│   └── create-eks.sh              # Full EKS bootstrap helper script
├── terraform/                     # Gitlink (57086567) referencing Terraform IaC module
├── docker-compose.yaml            # Full 14-container local stack (5 DBs, Redis, Eureka, APIs, Gateway, Web)
├── Jenkinsfile                    # Jenkins -> AWS ECR pipeline
├── jenkinsfile.aws                # Jenkins -> AWS ECR + GitOps (aws-gitops) pipeline
├── jenkinsfile.backup             # Full multi-service test + Docker Compose build & Docker Hub push pipeline
├── argocd.yaml                    # ArgoCD GitOps application definition
├── argocd-script.sh               # ArgoCD installation & NodePort/port-forward script
├── ekscreate.sh                   # AWS EKS + OIDC + ALB Controller + EBS CSI setup script
├── kub.sh                         # Helper script to apply k8s/ manifests & restart deployments
└── test.sh                        # Helper script to build & push all 7 Docker Hub images
```

---

## Known Gaps & Next Steps

Based on the current state of the repository (`main` at commit `b7c72b4`):

1. **Terraform Submodule/Gitlink (`terraform/`)**: Commit `b7c72b4` added `terraform` as a gitlink (`160000` pointing to `57086567`) without a `.gitmodules` file. Adding `.gitmodules` (or committing the `.tf` manifests directly) will let collaborators clone the Terraform code cleanly.
2. **Payment -> Order Confirmation Feign Call**: In `PaymentServiceImp.payForOrder`, `orderFeignClient.paymentSuccess(...)` is commented out (and `Order.paymentId` is `Long` while `Payment.paymentId` is `"TXN-<UUID>"`). Currently, `epharmacy-frontend/src/pages/Checkout.jsx` calls `PUT /order/{orderId}/payment-success` after `POST /payment/pay` using a timestamp ID so order status transitions to `CONFIRMED`, medicine stock decrements, and the cart clears.
3. **Multi-Service AWS Jenkins Pipeline**: `Jenkinsfile` and `jenkinsfile.aws` are currently scoped to `SERVICE_DIR = 'pharmacy-user-service'`; parameterizing `SERVICE_DIR` / `ECR_REPO` (or using a matrix/multi-branch loop like `jenkinsfile.backup`) will automate ECR + GitOps updates for all 7 microservices and the frontend.
4. **Gateway CORS Hardening**: `pharmacy-api-gateway-service` currently allows `allowedOriginPatterns: "*"` for local/demo convenience; tighten this back to `${CORS_ALLOWED_ORIGINS}` before handling production user data.
5. **Order Tracking Auth Rule**: `TrackOrder.jsx` presents `/track-order` (`GET /order/getorderid/{orderId}`) as a sign-in-free lookup, whereas `pharmacy-order-service`'s `SecurityConfiguration` currently requires authentication (`.anyRequest().authenticated()`). Either permit `GET /order/getorderid/**` or keep it gated behind login.
