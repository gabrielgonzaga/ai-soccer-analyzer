# GEMINI.md: Soccer CV Analytics Project Guidelines

Welcome! This is the master guidelines index for the **Soccer CV Tactical Analytics Platform**, integrating **Python (CV Engine)**, **TypeScript (API Gateway)**, and **Dart/Flutter (Client App)** under a serverless **Google Cloud** infrastructure.

---

## 1. Specifications Directory & Files

All core specifications, requirements, and testing architectures reside here. Do not distribute specs in other folders. Always refer to those files when implementing a feature.

| Specification File | Purpose & Contents |
| :--- | :--- |
| **[`product.md`](product.md)** | High-level product requirements, target personas, functional features, and non-functional goals. |
| **[`spec/research_report.md`](spec/research_report.md)** | 2025–2026 computer vision trends (YOLOv11 + SAM 2 tracking), sports models, and research repositories. |
| **[`spec/system_architecture.md`](spec/system_architecture.md)** | Google Cloud service map, component specifications, and the unified JSON tracking coordinates schema. |
| **[`spec/tdd_strategy.md`](spec/tdd_strategy.md)** | Isolated testing setups (pytest, Jest, flutter_test), mocking definitions, and the Cloud Build pipeline. |
| **[`spec/design.md`](spec/design.md)** | Brand identity, design system tokens, typography rules, color palettes, and UI rules following the Google Labs `DESIGN.md` standard. |

---

## 2. Strict Coding Conventions

* **Python (CV Engine)**: Follow PEP 8 (`black`/`isort`), mandate strict type hinting, use structured JSON logging (stdout), and handle exceptions explicitly.
* **TypeScript (API)**: Maintain strict configuration (`strict: true`), enforce ESLint/Prettier, follow NestJS design patterns, use Prisma ORM safely, and validate input payloads with DTOs (`class-validator`).
* **Dart/Flutter (Client)**: Follow Effective Dart, use the **BLoC** pattern to decouple states, optimize `CustomPainter` loops (avoid in-paint allocations), and maintain strong static typing.

---

## 3. Master Architectural Rules & System Steering

### Rule 1: "Specs-First" Changes
Always edit the appropriate specification file under `spec/` or `product.md` *before* implementing any code or API modifications.

* **Design System & Visual Consistency (`spec/design.md`)**:
  * **When to use**: Always consult or edit `spec/design.md` before writing, refactoring, or reviewing any user interface code, CSS files, widgets, typography, or custom layout elements.
  * **How to use**: This file strictly follows the **Google Labs `DESIGN.md` specification** (combining YAML front matter design tokens with detailed markdown visual rationale). Any proposed alterations to the visual theme, colors, typography styles, or layout margins must be defined in `spec/design.md` first to guarantee brand consistency and avoid AI-driven visual drift.

### Rule 2: Honor the Unified Data Schema
The JSON tracking coordinate file (defined in `spec/system_architecture.md`) is the single source of truth between the Python worker and the Flutter client. Never change coordinate fields or metrics schemas without updating the spec first.

### Rule 3: Strict Test-Driven Development (TDD)
Write isolated, offline-capable unit/widget tests (adhering to `spec/tdd_strategy.md`) before writing production code. Maintain sub-second test loops.

### Rule 4: Preserving Repository Cleanliness
No placeholder files or un-tracked script folders in the root. Keep all temporary tests, media, or experimental work inside a dedicated `scratch/` directory.

### Rule 5: Python Dependency Management via `uv`
Always use **`uv`** to manage, install, and lock Python dependencies (`uv pip install`, `uv run`, `uv sync`). Never use raw `pip` or `venv` directly if `uv` is available.

### Rule 6: Prefer Google Cloud's Native Technology
Always prefer **Google Cloud Platform (GCP)** services (Cloud Run, Cloud SQL, GCS, Cloud Tasks, Pub/Sub, Cloud Logging, and Cloud Build) for hosting, database, storage, queues, and CI/CD operations. Do not introduce alternative clouds or third-party SaaS unless explicitly requested.

---

## 4. How to Edit the Specifications

* Use `replace_file_content` to make surgical updates rather than complete rewrites.
* Keep explanations technical, objective, and concise. Avoid polite or self-congratulatory language.
