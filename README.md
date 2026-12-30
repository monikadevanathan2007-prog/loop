<p align="center"> <strong> LOOP – Campus Lost & Found Platform </strong></p>

<p align="center">   <strong>Find it. Return it. Keep it moving.</strong> </p>

<p align="center">   A smarter way to reconnect people with their lost belongings. </p>

---

## About LOOP

LOOP is a campus-focused Lost & Found platform designed to help students and college communities report missing belongings, discover found items, submit ownership claims, and coordinate item recovery.

Instead of depending on traditional notice boards, WhatsApp groups, or word of mouth, LOOP brings the lost-and-found process into one organised digital platform.

Our long-term vision is to transform LOOP into a **multi-college platform**, connecting different educational institutions through one central system while keeping each college community's information separate.

## Vision

**One platform. Multiple campuses. Better recovery.**

LOOP aims to make finding lost belongings easier, faster, and more reliable through technology, community participation, and verified recovery workflows.

## Key Features

### 1. Lost & Found Reporting

- Report lost belongings with relevant descriptions.
- Publish found-item reports.
- Organise reports by item category.
- Track item status.

### 2. Smart Item Discovery

- Browse lost and found listings.
- Search and filter available reports.
- View possible matches using category, keywords, and dates.

### 3. Claim Management

- Submit claims for found belongings.
- Review and manage ownership claims.
- Approve or reject claims.
- Track the recovery process.

### 4. User Dashboard

- View personal reports and activities.
- Monitor claim progress.
- Manage profile information.
- Access relevant notifications.

### 5. Administration

- Manage reports and users.
- Review claims.
- Moderate suspicious listings.
- Manage item recovery workflows.

### 6. Data Management

- Supabase database integration.
- Row Level Security policies.
- Photo storage support.
- JSON backup functionality for personal reports.

## How LOOP Works

1. A student reports a lost or found item.
2. Other users browse and search available listings.
3. LOOP suggests possible matches based on item information.
4. A user submits an ownership claim.
5. The claim is reviewed and approved or rejected.
6. The item is handed over.
7. The owner confirms recovery.

## Item Recovery Workflow

`Active → Claim Pending → Claim Approved → Handed Over → Recovered → Closed`

## Technology Stack

| Technology       | Purpose                   |
| ---------------- | ------------------------- |
| HTML5            | Application structure     |
| CSS3             | UI and responsive styling |
| JavaScript       | Application functionality |
| Supabase         | Backend and database      |
| PostgreSQL       | Data storage              |
| Supabase Auth    | Authentication            |
| Supabase Storage | Item photographs          |
| Git & GitHub     | Version control           |

## Project Structure

```text
LOOP/
│
├── index.html
├── styles.css
├── config.js
├── README.md
│
├── js/
│   ├── app.js
│   ├── api.js
│   └── demo.js
│
├── supabase/
│   ├── schema.sql
│   ├── 002_alerts_and_speed.sql
│   └── functions/
│       └── match-email/
│           └── index.ts
│
└── tests/
    ├── test_db.py
    ├── test_ui.py
    └── stub.sql
```

## Getting Started

### Prerequisites

- Visual Studio Code
- Git
- A modern web browser
- Python 3 (for the alternative local server)
- Supabase account (for backend integration)

### 1. Clone the repository

```bash
git clone https://github.com/monikadevanathan2007-prog/LOOP.git
```

### 2. Open the project

```bash
cd LOOP
code .
```

### 3. Run locally

Recommended: install the Live Server extension in VS Code.

Open `index.html`, right-click, and select **Open with Live Server**.

Alternatively:

```bash
python -m http.server 5500
```

Open:

```text
http://localhost:5500
```

The application can run in demo mode using sample data when Supabase credentials are empty.

### 4. Configure Supabase

1. Create a project at [https://supabase.com](https://supabase.com).
2. Open the SQL Editor.
3. Execute `supabase/schema.sql`.
4. Execute `supabase/002_alerts_and_speed.sql`.
5. Open Project Settings → API.
6. Copy the project URL and anon/publishable key.
7. Add the values to `config.js`.

```javascript
window.LOOP_CONFIG = {
  SUPABASE_URL: 'YOUR_SUPABASE_URL',
  SUPABASE_ANON_KEY: 'YOUR_SUPABASE_ANON_KEY'
};
```

**Security:** Never expose your Supabase service-role key or private credentials in the public repository.

## Current Development Status

LOOP currently includes the core campus lost-and-found workflows and a demo mode.

| Component                         | Status                                  |
| --------------------------------- | --------------------------------------- |
| User interface                    | Implemented                             |
| Demo mode                         | Implemented                             |
| Lost and found reporting          | Implemented                             |
| Search and filtering              | Implemented                             |
| Claim management                  | Implemented                             |
| Possible match suggestions        | Implemented                             |
| Admin workflows                   | Implemented                             |
| Supabase integration              | Implemented, requires live verification |
| Multi-college database foundation | Present                                 |
| Multi-college onboarding          | Planned                                 |
| Central Super Admin system        | Planned                                 |
| AI-powered image matching         | Planned                                 |
| In-app messaging                  | Planned                                 |
| Mobile application                | Planned                                 |

Some backend integrations and security workflows still require testing against a real Supabase project.

## Future Roadmap

Our goal is to evolve LOOP into a scalable multi-college platform.

### Phase 1 – Core Platform

- Improve user experience.
- Complete backend integration.
- Test reporting and claim workflows.

### Phase 2 – Multi-College Expansion

- College registration and onboarding.
- College-specific communities.
- College administrator dashboards.
- Strict college-level data isolation.

### Phase 3 – Intelligent Features

- Advanced item matching.
- Image-based item discovery.
- Real-time notifications.
- Improved recovery tracking.

### Phase 4 – Platform Expansion

- Multi-college deployment.
- Mobile-friendly experience.
- QR-based item identification.
- Broader institutional adoption.

## Testing

JavaScript syntax checks:

```bash
node --check js/app.js
node --check js/api.js
node --check js/demo.js
```

UI tests:

```bash
python -m pip install playwright
python -m playwright install chromium
python tests/test_ui.py
```

Database tests require a compatible local PostgreSQL setup, as described in the test file.

## Project Goals

- Reduce the difficulty of finding lost belongings.
- Encourage responsible campus communities.
- Improve communication between people who lose and find items.
- Build a reliable recovery process.
- Make the platform accessible to multiple educational institutions.

## Current Limitations

- College onboarding is not yet automated.
- Multiple colleges are not yet fully supported through a self-service administration system.
- Possible matching is rule-based, not AI-powered.
- Ownership claims still require human verification.
- Live Supabase integrations need end-to-end testing.

## Author

**Monika Devanathan**

Computer Science & Engineering Student | Developer & Product Builder

GitHub: [https://github.com/monikadevanathan2007-prog](https://github.com/monikadevanathan2007-prog)

---

\<p align="center">
&#x20; \<strong>LOOP – Find it. Return it. Keep it moving.\</strong>
\</p>

*Building a more connected campus community, one recovered item at a time.*
