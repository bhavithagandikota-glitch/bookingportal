# Prompt 1:  I have this challenge to create booking portal using some conditions attached in screenshots. I know some components like website will be using html and this need to store the data.
# Answer 1: 
This challenge is really a **backend and database engineering test** disguised as a booking website. While you do need an HTML frontend so users can interact with it, the reviewers will mainly test what happens under the hood when many people try to grab the last few seats at the exact same millisecond.

## 1. How the System Fits Together

To meet the requirements, your portal needs three connected layers:

* **Frontend (HTML, CSS, JavaScript):** The pages users click through—sign up/log in, browse events with live seat counts, place a timed hold, confirm/cancel, and view "My Bookings".


* **Backend (API Server):** Receives requests from the frontend, verifies who is logged in, enforces ownership rules, and talks to the database.


* **Database (PostgreSQL):** Stores users, events, holds, and bookings permanently (not in server memory) and acts as the referee that prevents double-booking.



## 2. Recommended Free Tech Stack

Because you have 7 days and need to understand every line of code you submit, keep the stack simple and standard:

* **Frontend:** Plain **HTML + CSS + Vanilla JavaScript** (served directly by your backend—no complex frontend framework needed).
* **Backend:** **Node.js + Express** (lets you use JavaScript everywhere) *or* **Python + FastAPI**.
* **Database:** **PostgreSQL** hosted for free on **Neon** or **Supabase**. Using raw SQL queries (instead of a heavy ORM) makes it much easier to see and explain the database locks.
* **Hosting:** **Render** (free tier connects directly to your GitHub repo and gives you a public URL).

## 3. How to Satisfy the 5 Core Guarantees (G1–G5)

AI coding tools often get these subtly wrong—catching and fixing those mistakes is exactly what you should document in `PROMPTS.md`.

* **G1 — No oversell, ever:** Do not check seat availability with an `if` statement in JavaScript/Python; two simultaneous requests will both read "1 seat left" and both succeed. Instead, wrap the hold creation in a **PostgreSQL transaction** that locks the event row (`SELECT ... FOR UPDATE`), or use a conditional atomic update (`UPDATE events SET ... WHERE available >= $n`), backed by a database `CHECK (available >= 0)` constraint.
* **G2 — Holds release themselves:** Give every hold an `expires_at` timestamp (e.g., `NOW() + INTERVAL '2 minutes'`). Before checking availability or creating a new hold, run a query inside the same transaction to mark any unconfirmed holds with `expires_at < NOW()` as `EXPIRED` and return their seats to inventory (lazy expiry). You can also add a background timer (`setInterval`) to sweep expired holds every few seconds.
* **G3 — Confirm is idempotent:** Have the frontend generate a unique `idempotency_key` (like a UUID) when a user clicks Confirm, and store it in a `UNIQUE` column in the database. If the same key is sent twice (e.g., double-click or network retry), detect the existing record and return that exact same booking instead of creating a second one.
* **G4 — Owners only:** Identify the user from a server-side session cookie or signed JWT token—never trust a `user_id` sent in the request body. On every confirm or cancel endpoint, verify `hold.user_id === loggedInUser.id` on the server and return `403 Forbidden` if it does not match.
* **G5 — The books reconcile:** Ensure `available = capacity - active_holds - confirmed_bookings` is always mathematically exact. The cleanest way is either calculating availability dynamically from active holds + confirmed bookings while holding a row lock on the `events` table, or updating a cached `available_seats` column strictly inside the same atomic DB transaction whenever a hold is created, expired, or cancelled.



## 4. Suggested 7-Day Plan

Commit to your private GitHub repository at the end of each milestone, since the reviewers check your commit history.

| Day | Focus | Deliverable / Check |
| --- | --- | --- |
| **Day 1** | Setup & Schema | Create private GitHub repo, set up PostgreSQL (Neon/Supabase), and design tables: `users`, `events`, `holds`, `bookings`. |
| **Day 2** | Auth & Events | Build Sign Up / Log In (hashed passwords + JWT/cookies), Create Event, and Browse Events endpoints. |
| **Day 3** | Hold & Expiry (G1, G2) | Implement transactional seat holding with row locking and lazy expiry-on-read/write. |
| **Day 4** | Confirm & Cancel (G3, G4, G5) | Add idempotent confirmation, server-side ownership checks, and seat return on cancel. |
| **Day 5** | Frontend UI | Build clean HTML/JS pages for login, event list with live availability, hold countdown timer, and "My Bookings." |
| **Day 6** | Stress Testing | Write a small script that fires 50 concurrent hold requests at a 10-seat event and verify `active_holds + confirmed_bookings <= 10` and exact reconciliation. |
| **Day 7** | Deploy & Polish | Deploy to Render, finalize `PROMPTS.md` with AI mistakes you caught, test the live URL, and prepare to flip the repo public at the deadline.

 

Do you want to build the backend with **Node.js (Express)** or **Python (FastAPI)** so we can design your PostgreSQL database tables first?



# prompt 2: lets setup github first because i need to save prompts.md for each step in github. can i do ntirely on github website?
# answer2 : 
Yes, you can do the entire project—creating files, editing code, committing changes, and even deploying—directly on the **GitHub website** without installing Git on your computer. Because your project is just HTML, CSS, JavaScript, and SQL files, the web interface is more than enough.

### Step 1: Create Your Private Repository

1. Log in to [github.com](https://github.com) and click the **`+`** icon in the top-right corner, then select **New repository**.
2. Give it a clean name (e.g., `event-booking-portal`).
3. Under visibility, select **Private**—the challenge requires keeping it private until the deadline, then switching it to public.


4. Check the box for **Add a README file** (this initializes the repo so you can start adding files immediately).
5. Click **Create repository**.

### Step 2: Create `PROMPTS.md`

1. Inside your new repository, click **Add file** → **Create new file**.
2. In the filename box at the top, type `PROMPTS.md` (exact spelling and capitalization).
3. Paste this starter template into the editor:

```markdown
# AI Prompts & Corrections Log

## Entry 1: Architecture & Tech Stack
- **Goal:** Choose a stack that satisfies G1–G5 without needing heavy backend boilerplate.
- **Decision:** Chose HTML/CSS/Vanilla JS + Supabase (PostgreSQL) so database locks, RLS, and idempotency are enforced directly in Postgres.
- **AI Mistakes Caught / Adjustments:** *(Log any bugs, wrong SQL, or edge cases you catch as you build)*

```

4. Click the green **Commit changes...** button in the top-right.
5. Write a clear commit message like `Initial setup: add PROMPTS.md` and click **Commit changes**.

### Two Quick Tips for Working on the GitHub Website

* **Commit every milestone:** Reviewers read your commit history, so make a separate commit each time you finish a feature (e.g., `Add database schema`, `Add hold RPC function`, `Build login UI`) rather than pasting everything at once.


* **Built-in Web Editor:** Whenever you are on your repository page, press the **`.`** (period) key on your keyboard. GitHub will open a full VS Code editor right in your browser (`github.dev`), making it much easier to edit multiple HTML/CSS/JS files and commit them with one click.

Once your private repo and `PROMPTS.md` are created, let me know and we will set up your free **Supabase** project next.


# Prompt 3: which database is perfect for minimal coding? supabase or neon

# answer 3: 
For **minimal coding**, **Supabase** is the clear winner.

Both Supabase and Neon give you a real PostgreSQL database, which satisfies the challenge requirements. The difference is that **Neon is just a database**, while **Supabase is a database plus a ready-made backend**.

### Supabase vs. Neon for This Challenge

| Feature | Supabase (Minimal Coding) | Neon (Pure Database) |
| --- | --- | --- |
| **User Accounts (Sign up / Log in)** | **Built-in.** Handled in a few lines of JS (passwords, sessions, and JWT tokens are automatic). | **Manual.** You must write signup/login endpoints, password hashing (`bcrypt`), and JWT/session logic. |
| **Backend Server (Express / FastAPI)** | **Optional.** Your HTML/JS frontend can talk directly to Supabase safely using Postgres SQL functions. | **Required.** You must build, configure, and host a separate backend server (e.g., on Render). |
| **Enforcing G4 (Owners Only)** | Built-in **Row Level Security (RLS)** enforces ownership directly inside PostgreSQL. | You write server-side middleware and ownership checks in your backend code. |
| **Enforcing G1–G3 & G5 (Locks, TTL, Idempotency)** | Written directly as **PostgreSQL Functions (RPC)**—clean, atomic, and guaranteed at the database level. | Written as SQL queries inside your backend API routes. |
| **Deployment** | Host your single HTML/JS file for free on Vercel, Netlify, or GitHub Pages. | Deploy both your backend server (Render) and connect it to Neon. |

### Why Supabase Cuts Your Code in Half

With Supabase, you can skip writing a Node.js or Python backend entirely and build the whole portal with just **two pieces**:

1. **Frontend (HTML + CSS + Vanilla JS):** Uses the `supabase-js` library to sign users in, display events, and call your database functions.
2. **PostgreSQL SQL Functions (inside Supabase):** You write 3 short SQL functions (`create_hold`, `confirm_hold`, `cancel_booking`) directly in Supabase's SQL editor. Because they run inside PostgreSQL:
* **G1 (No oversell)** is automatically handled by row locks (`SELECT ... FOR UPDATE`) inside the function.


* **G2 (Auto-expiry)** runs lazily at the start of every read/hold.


* **G3 (Idempotency)** is enforced with a `UNIQUE` key on `idempotency_key`.


* **G4 (Owners only)** is enforced server-side by checking `auth.uid()` inside the SQL function and via RLS policies—so nobody can bypass it by tampering with the frontend.





### Two Things to Watch Out For with Supabase

* **Don't forget RLS:** If you leave Row Level Security turned off on a table, anyone with your public Supabase key could edit rows directly, which would fail **G4 (Owners only)**. Turning RLS on and routing all writes through your SQL functions prevents this completely.


* **Inactivity Pause:** Supabase's free tier pauses a project after 7 days of zero database activity. During your 7-day build this won't happen, just remember to open your live site once after submitting so it stays awake when reviewers test it.



### When to Pick Neon Instead

Only pick **Neon** if you *want* to write a traditional Node.js (Express) or Python (FastAPI) backend and prefer writing standard API routes rather than learning Supabase's RLS and SQL RPC functions.

Would you like to go with the **minimal-code Supabase setup** (HTML/JS + Postgres SQL functions) and start by setting up your database tables?



# Prompt4 : i am not that famiiar with backend coding. I am familiar with html,css and littel bit javascript. so we shall proceed with supabase. help me setup.
# Answer4: 
Let’s get your Supabase project set up and connected to a basic HTML file in 5 steps.

## Step 1: Create Your Supabase Project

1. Go to [supabase.com](https://supabase.com), click **Start your project**, and sign in with your GitHub account.
2. Click **New Project**.
3. Fill in:
* **Name:** e.g., `booking-portal`
* **Database Password:** Generate a strong password and save it somewhere safe.
* **Region:** Choose the closest one to you (e.g., **Mumbai** or **Singapore**).


4. Click **Create new project** and wait about 1–2 minutes for it to finish provisioning.

## Step 2: Get Your Project URL and Publishable Key

1. In your project dashboard, click the **Connect** button at the top (or go to **Settings > API Keys** in the left sidebar).
2. Copy two values:
* **Project URL** (looks like `[https://xyzcompany.supabase.co](https://xyzcompany.supabase.co)`)
* **Publishable key** (starts with `sb_publishable_...`)



> **Security note:** The **Publishable key** is safe to put in your HTML/JavaScript code because Row Level Security (RLS) protects your data. Never put the **Secret key** (`sb_secret_...`) in your frontend files.

## Step 3: Disable Email Confirmation (Recommended for Testing)

By default, Supabase asks new users to click a verification link in their email before logging in, which slows down testing.

1. In the left sidebar, go to **Authentication > Providers > Email**.
2. Toggle **Confirm email** to **OFF** and click **Save**.

## Step 4: Create Your Database Tables

1. In the left sidebar, click **SQL Editor** and then **New query**.
2. Paste the following SQL and click **Run**. This creates your `events`, `holds`, and `bookings` tables and turns on Row Level Security (RLS) so users can only view their own holds and bookings:

```sql
-- 1. Events table
create table public.events (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  capacity integer not null check (capacity > 0),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

-- 2. Holds table (short-lived seat reservations)
create table public.holds (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  seats integer not null check (seats > 0),
  status text not null default 'ACTIVE' check (status in ('ACTIVE', 'CONFIRMED', 'CANCELLED', 'EXPIRED')),
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);

-- 3. Bookings table (confirmed holds)
create table public.bookings (
  id uuid primary key default gen_random_uuid(),
  hold_id uuid not null unique references public.holds(id),
  event_id uuid not null references public.events(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  seats integer not null check (seats > 0),
  status text not null default 'CONFIRMED' check (status in ('CONFIRMED', 'CANCELLED')),
  idempotency_key text not null unique,
  created_at timestamptz not null default now()
);

-- 4. Enable Row Level Security (RLS) on all tables
alter table public.events enable row level security;
alter table public.holds enable row level security;
alter table public.bookings enable row level security;

-- 5. Basic Read Policies
-- Anyone logged in can view events
create policy "Authenticated users can view events"
  on public.events for select
  to authenticated
  using (true);

-- Anyone logged in can create an event
create policy "Authenticated users can create events"
  on public.events for insert
  to authenticated
  with check (auth.uid() = created_by);

-- Users can only view their own holds and bookings (G4)
create policy "Users can view own holds"
  on public.holds for select
  to authenticated
  using (auth.uid() = user_id);

create policy "Users can view own bookings"
  on public.bookings for select
  to authenticated
  using (auth.uid() = user_id);

```

*(Notice we did **not** add `insert` or `update` policies for `holds` and `bookings`. That is intentional—in the next step, we will force all holds, confirmations, and cancellations to go through locked PostgreSQL functions so no one can bypass your capacity or ownership rules.)*

## Step 5: Test the Connection in `index.html`

Create a folder on your computer for your project (and initialize your private GitHub repo inside it). Create a file named `index.html`, paste this code, and replace `YOUR_PROJECT_URL` and `YOUR_PUBLISHABLE_KEY` with your values from Step 2:

```html
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <title>Booking Portal - Setup Test</title>
</head>
<body>
  <h1>Booking Portal Setup Test</h1>
  <p id="status">Testing connection...</p>

  <script type="module">
    import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js/+esm';

    const SUPABASE_URL = 'YOUR_PROJECT_URL';
    const SUPABASE_KEY = 'YOUR_PUBLISHABLE_KEY';

    const supabase = createClient(SUPABASE_URL, SUPABASE_KEY);

    // Quick connection check
    const { data, error } = await supabase.auth.getSession();
    const statusEl = document.getElementById('status');

    if (error) {
      statusEl.textContent = 'Error: ' + error.message;
    } else {
      statusEl.textContent = 'Connected to Supabase successfully!';
    }
  </script>
</body>
</html>

```

Open `index.html` in your browser (using VS Code's **Live Server** extension works best so browser security rules don't block the ES module import). You should see **"Connected to Supabase successfully!"**.

Let me know once you see that message (or if you hit any error), and we'll add the **PostgreSQL functions** for holding, confirming, and cancelling seats!




