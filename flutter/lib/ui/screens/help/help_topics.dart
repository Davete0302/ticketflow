const helpTopics = <Map<String, dynamic>>[
  {
    "id": "modes",
    "category": "Getting Started",
    "title": "Choose Local or Server Mode",
    "roles": ["all"],
    "intro":
        "Choose your workspace before signing in; Local and Server data are separate.",
    "steps": [
      "Use Flutter Local Mode for the installation’s local SQLite workspace.",
      "Use Flutter Server Mode for the shared Laravel/MySQL workspace; React uses the server workspace.",
      "Enter the administrator-provided API address in Flutter connection settings. Use HTTPS for remote access.",
      "Sign in with an account belonging to that workspace.",
      "If REST works but Live reconnects, continue supported REST actions and ask the administrator to check Reverb.",
    ],
    "example":
        "A locally created ticket is not automatically copied to the server.",
    "faqs": [
      {
        "question": "Does switching mode migrate tickets?",
        "answer":
            "No automatic Local-to-Server migration is provided by the mode selector.",
      },
      {
        "question": "Can Local Mode run server integrations?",
        "answer":
            "Integrated n8n/Ollama, SLA and live notifications require Server Mode.",
      },
      {
        "question": "How do I start an empty Local workspace?",
        "answer":
            "Use the first-run administrator setup offered by Flutter for that local workspace, then create local accounts where authorized. Server accounts do not automatically become Local accounts.",
      },
    ],
    "links": [
      {
        "label": "Profile & Settings",
        "web": "/settings",
        "flutter": "/profile",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported": "React has no Local SQLite Mode.",
  },
  {
    "id": "initial",
    "category": "Getting Started",
    "title": "Initial setup and connectivity",
    "roles": ["administrator"],
    "intro":
        "The administrator must prepare the deployment before distributing access.",
    "steps": [
      "Prepare Laravel, MySQL and the existing PHP launcher. Keep credentials in ignored environment files.",
      "If no administrator exists, use the existing ticketflow:bootstrap-admin command and enter the password interactively.",
      "Start the configured API and React services. Provide a reachable HTTPS application address before inviting remote users.",
      "Start Reverb for live updates and the Laravel scheduler for scheduled SLA, automation and AI dispatch.",
      "Create accounts, teams and compatible categories. Review SLA and integration settings before enabling them.",
    ],
    "example":
        "127.0.0.1:8000 is local to the server computer; it is not a public customer portal.",
    "faqs": [
      {
        "question": "Is there a default administrator password?",
        "answer": "No. Initial administrator setup is interactive.",
      },
      {
        "question": "Does TicketFlow generate a public URL?",
        "answer":
            "No. The deployment owner must publish and provide the actual reachable address.",
      },
    ],
    "links": [
      {
        "label": "Manage Users",
        "web": "/administration?section=users",
        "flutter": "/users",
        "permission": "users.manage",
        "serverOnly": false,
        "admin": true,
      },
      {
        "label": "Manage Teams",
        "web": "/administration?section=teams",
        "flutter": "/teams",
        "permission": "settings.manage",
        "serverOnly": false,
        "admin": true,
      },
      {
        "label": "Manage Categories",
        "web": "/administration?section=categories",
        "flutter": "/categories",
        "permission": "settings.manage",
        "serverOnly": false,
        "admin": true,
      },
      {
        "label": "SLA Policies",
        "web": "/sla-policies",
        "flutter": "/sla-policies",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
      {
        "label": "Open Automation",
        "web": "/automation",
        "flutter": "/automation",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "access",
    "category": "Customers",
    "title": "Get an account and access TicketFlow remotely",
    "roles": ["customer", "administrator"],
    "intro":
        "Customers need an administrator-provisioned account and the organization’s actual application URL.",
    "steps": [
      "Ask support for a Customer account and the published web address. Public self-registration is not implemented.",
      "An administrator creates the account in Users and shares its username and temporary password privately.",
      "Open the supplied HTTPS web URL on your device. Join the approved network/VPN first if the deployment is private.",
      "Do not use localhost, 127.0.0.1, n8n port 5689 or the Ollama URL as the customer portal: those are local/internal services.",
      "Sign in and complete the temporary-password change if prompted.",
      "If unreachable, ask the administrator to check deployment, DNS, HTTPS and network access. A working local project alone does not allow remote access.",
    ],
    "example":
        "https://support.example.org is an illustrative URL, not an address configured by this project.",
    "faqs": [
      {
        "question": "Can customers register themselves?",
        "answer":
            "No. The current apps and API do not offer public signup. An administrator must create the account.",
      },
      {
        "question": "Can a customer use Flutter remotely?",
        "answer":
            "Only with a supplied compatible Flutter client in Server Mode and the administrator’s reachable API configuration. Client distribution and public hosting are not automatic.",
      },
      {
        "question": "Forgot a password?",
        "answer":
            "Contact an administrator for reset. There is no public reset-by-email flow.",
      },
    ],
    "links": [
      {
        "label": "Profile & Settings",
        "web": "/settings",
        "flutter": "/profile",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported":
        "Public deployment, public self-registration and email verification are not supplied automatically.",
  },
  {
    "id": "request",
    "category": "Customers",
    "title": "Submit a clear support request",
    "roles": ["customer", "administrator"],
    "intro":
        "A specific description helps support reproduce and classify an issue.",
    "steps": [
      "Open Tickets → Create Ticket and use the permitted Customer Support request type.",
      "Choose the most relevant available category. Ask support if no suitable category exists.",
      "Write a specific title and describe the expected result, actual result, start time, impact and steps already tried.",
      "Choose a permitted priority reflecting the impact: Critical red, High red-orange, Medium amber, Low green.",
      "Submit, record the reference and open the ticket to review it and add evidence.",
    ],
    "example":
        "Title: “Order history will not load”. Description: “Since 09:15, Orders is blank in Chrome. Signing out did not help. Expected: my last 10 orders; actual: an empty panel.”",
    "faqs": [
      {
        "question": "Can I create for someone else?",
        "answer":
            "Creating on behalf of another eligible requester is a staff permission.",
      },
      {
        "question": "Can I use an Internal IT category?",
        "answer":
            "Customers use their permitted Customer Support scope; the server validates category/type compatibility.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
      {
        "label": "Submit Support Request",
        "web": "/tickets/new",
        "flutter": "/tickets/new",
        "permission": "tickets.create_customer",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "evidence",
    "category": "Customers",
    "title": "Attach evidence, track tickets and reply",
    "roles": ["customer", "administrator"],
    "intro":
        "Continue the same ticket instead of creating duplicates for each update.",
    "steps": [
      "Use My Tickets or search the reference, then open the authorized ticket.",
      "Review status, public conversation and tracked SLA information.",
      "Use the available attachment controls in Conversation or Attachments. Follow displayed type/size limits and validation errors.",
      "Upload redacted screenshots or relevant files; never include passwords or unnecessary personal data.",
      "While active, write a public reply and explicitly send it. Check that it appears in Conversation.",
      "Use Notifications and pagination to follow subsequent updates.",
    ],
    "example":
        "“The error still happens at 14:05. The attached redacted screenshot shows the request ID.”",
    "faqs": [
      {
        "question": "Can customers see internal notes?",
        "answer": "No. Staff-only notes are not visible to customers.",
      },
      {
        "question": "Can I reply after resolution?",
        "answer":
            "Terminal tickets do not offer the active reply composer. Use eligible reopening or contact support.",
      },
      {
        "question": "Will an email reply become a comment?",
        "answer":
            "Do not assume email ingestion: this implemented flow uses in-app replies.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
      {
        "label": "Open Notifications",
        "web": "/notifications",
        "flutter": "/notifications",
        "permission": "",
        "serverOnly": true,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "resolution",
    "category": "Customers",
    "title": "Review and acknowledge resolution",
    "roles": ["customer", "administrator"],
    "intro":
        "Customer acknowledgement is different from a staff status transition.",
    "steps": [
      "Read the agent’s resolution instructions and try the fix.",
      "If still active, acknowledge success in a public reply so the agent can resolve/close it using permitted actions.",
      "If already Resolved and the fix works, leave it resolved. There is no separate customer acceptance button.",
      "If unresolved, use Reopen when eligible within seven days of resolution and provide a clear reason; requester reply permission is required.",
      "For Closed/Cancelled tickets, an expired window or no available action, contact support for the appropriate staff action.",
    ],
    "example":
        "Active-ticket acknowledgement: “The reset worked and I can sign in again.” Reopen reason: “The same error returned after restart.”",
    "faqs": [
      {
        "question": "Can a customer click Confirm Resolution or Close?",
        "answer":
            "No dedicated customer Confirm Resolution/Accept button exists. Normal Close is a staff transition.",
      },
      {
        "question": "Does the seven-day rule cover every terminal state?",
        "answer":
            "The requester window applies to Resolved. Closed/Cancelled reopening is more restricted.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported":
        "No customer acceptance workflow or satisfaction survey is implemented.",
  },
  {
    "id": "employee",
    "category": "Employees",
    "title": "Report an internal IT issue",
    "roles": ["employee", "administrator"],
    "intro": "Employees report their own Internal IT requests.",
    "steps": [
      "Sign in with the Employee account for the correct workspace.",
      "Open Tickets → Create Ticket and choose the permitted Internal IT type/category.",
      "Describe the device/software, symptom, start time, impact and troubleshooting already attempted.",
      "Submit, record the reference and attach permitted evidence.",
      "Track My Tickets and Notifications. Send public updates while the request is active.",
    ],
    "example":
        "“Finance laptop cannot join office Wi-Fi since 08:30. Other devices work; restart/reconnect did not help.”",
    "faqs": [
      {
        "question": "Can employees see every department ticket?",
        "answer":
            "No. Employee requester scope is their own authorized Internal IT tickets.",
      },
      {
        "question": "Can employees assign agents?",
        "answer":
            "Assignment is a staff action requiring ticket access and the appropriate grant.",
      },
    ],
    "links": [
      {
        "label": "Report Internal IT Issue",
        "web": "/tickets/new",
        "flutter": "/tickets/new",
        "permission": "tickets.create_internal",
        "serverOnly": false,
        "admin": false,
      },
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
      {
        "label": "Open Notifications",
        "web": "/notifications",
        "flutter": "/notifications",
        "permission": "",
        "serverOnly": true,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "roles",
    "category": "Administrators",
    "title": "Understand roles and permissions",
    "roles": ["all"],
    "intro":
        "Role labels, stored grants and ticket access all affect available actions.",
    "steps": [
      "Identify the account role: Administrator, Support Agent, Employee or Customer.",
      "Administrators need the relevant grants for users/settings; assigning roles has a separate permission.",
      "Agents work with assigned tickets and authorized active-team tickets, plus authorized own requests.",
      "Employees and customers use their own requester scope: Internal IT and Customer Support respectively.",
      "For a missing/forbidden action, ask an administrator to review active status, grants, assignment and team membership. Never bypass authorization.",
    ],
    "example":
        "User management does not by itself grant role-assignment permission.",
    "faqs": [
      {
        "question": "Can I design arbitrary custom roles?",
        "answer":
            "The UI uses the implemented fixed roles and stored permission checks, not a general role designer.",
      },
      {
        "question": "Do Help links grant access?",
        "answer":
            "No. Links respect role, permission and mode, and destination screens still enforce access.",
      },
    ],
    "links": [
      {
        "label": "Profile & Settings",
        "web": "/settings",
        "flutter": "/profile",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "kanban",
    "category": "Support Agents",
    "title": "Triage, assign and use Kanban",
    "roles": ["support_agent", "administrator"],
    "intro": "Kanban shows the currently loaded page of authorized tickets.",
    "steps": [
      "Choose Assigned to Me or All Authorized and search reference/title.",
      "Open Filter & Sort: Apply commits, Reset clears the draft, Cancel preserves the active view. The button shows the filter count.",
      "Switch Board/List, scroll for Closed/Cancelled and paginate for additional matches.",
      "Open the ticket and review description, category, assignment, age and SLA.",
      "Use Assignment when permitted and choose an eligible active team/agent.",
      "Use the card status control or supported drag action; required reasons and transition checks still apply.",
    ],
    "example":
        "Assign a network issue to the responsible active support team, then begin work with In Progress.",
    "faqs": [
      {
        "question": "Why is a ticket missing?",
        "answer":
            "Check filters, pagination, assignment, active-team membership and authorization.",
      },
      {
        "question": "Do column counts include every matching ticket?",
        "answer": "No. They describe the loaded page.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "agent-replies",
    "category": "Support Agents",
    "title": "Public replies, internal notes and metadata",
    "roles": ["support_agent", "administrator"],
    "intro":
        "Keep customer-facing replies separate from staff-only discussion.",
    "steps": [
      "Read the current conversation before composing.",
      "Select public reply or internal-note mode where permitted. Review visibility before sending.",
      "Attach allowed evidence and explicitly submit. AI Use Draft only fills the composer.",
      "Use permitted Edit/priority/category actions to correct metadata. Terminal tickets must be eligible for reopening first.",
      "For a version conflict, review refreshed ticket data before resubmitting; preserve the unsent draft.",
    ],
    "example":
        "Public: “Please retry signing in.” Internal: “Escalated to networking; do not request credentials.”",
    "faqs": [
      {
        "question": "Can every agent change priority?",
        "answer":
            "No. Editing, priority/category changes and internal notes have their own grants.",
      },
      {
        "question": "Does live refresh send or erase a draft?",
        "answer":
            "Drafts are preserved during background updates; sending still requires an explicit action.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "lifecycle",
    "category": "Support Agents",
    "title": "Use the supported ticket lifecycle",
    "roles": ["support_agent", "administrator"],
    "intro":
        "Use offered transitions; the server validates the state graph and required reasons.",
    "steps": [
      "Begin work from Open with In Progress or another permitted transition.",
      "Use Pending with a reason; indicate awaiting requester when offered.",
      "Resolve with the required reason when work is complete. Close from Resolved only with the permitted staff action.",
      "Use Cancelled with an appropriate reason.",
      "Reopen a resolved issue within the supported seven-day window when eligible; Closed/Cancelled reopening is more restricted.",
      "Review Activity for actual transitions and reasons.",
    ],
    "example":
        "Open → In Progress → Pending → In Progress → Resolved → Closed.",
    "faqs": [
      {
        "question": "Can I close directly from Open?",
        "answer":
            "The normal server transition graph does not offer that jump.",
      },
      {
        "question": "Does all Pending time pause SLA?",
        "answer":
            "Awaiting-requester pauses differ from other pending reasons. Read the server SLA state.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "sla",
    "category": "Support Agents",
    "title": "Read SLA targets, pauses and overdue state",
    "roles": ["support_agent", "administrator"],
    "intro":
        "Tracked tickets use server-calculated business time and their applied policy snapshot.",
    "steps": [
      "Open First Response and Resolution metrics in the ticket SLA panel.",
      "Check target, remaining business time, calendar, deadline and overdue indicators.",
      "Read Completed, Stopped, not-required or Paused state before interpreting the countdown.",
      "The detail panel refreshes server values independently every 30 seconds and warns when updates fail.",
      "Use the configured escalation process when overdue; policy edits do not rewrite an existing cycle.",
    ],
    "example":
        "A business-hours target late on Friday can continue next working day rather than expiring after the same wall-clock duration.",
    "faqs": [
      {
        "question": "Why does the timer stop overnight?",
        "answer":
            "The applied calendar excludes non-working windows unless configured 24/7.",
      },
      {
        "question": "Why is a ticket untracked?",
        "answer":
            "No matching policy was applied to that cycle; no retrospective deadline is fabricated.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
      {
        "label": "SLA Policies",
        "web": "/sla-policies",
        "flutter": "/sla-policies",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "users",
    "category": "Administrators",
    "title": "Create users and manage account access",
    "roles": ["administrator"],
    "intro":
        "Provision accounts privately and grant only the supported responsibilities.",
    "steps": [
      "Open Users with user-management permission and choose Create.",
      "Enter the required identity and unique username. Assign a fixed role only with role-assignment permission.",
      "Set a compliant temporary password in the form and deliver credentials privately.",
      "Provide the actual application URL/API configuration and explain the required first-sign-in password change.",
      "Use permitted edit, activate/deactivate and reset actions. Password reset revokes existing tokens.",
      "Recover administrator access through the existing secure reset mechanism, not database reset or a replacement account.",
    ],
    "example":
        "Use Customer for an external requester and Employee for an internal requester, not Support Agent by default.",
    "faqs": [
      {
        "question": "Is there a default password or public signup?",
        "answer":
            "No. Accounts are provisioned and temporary passwords are private.",
      },
      {
        "question": "Does reset preserve the account?",
        "answer":
            "Yes. The supported reset changes credentials/revokes tokens without requiring a new account.",
      },
    ],
    "links": [
      {
        "label": "Manage Users",
        "web": "/administration?section=users",
        "flutter": "/users",
        "permission": "users.manage",
        "serverOnly": false,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "teams",
    "category": "Administrators",
    "title": "Manage teams, members and categories",
    "roles": ["administrator"],
    "intro":
        "Active membership affects assignment and authorized ticket visibility.",
    "steps": [
      "Open Teams and create/edit the team and active status.",
      "Search eligible support members and select/unselect them, then save.",
      "Review preserved former-member entries before removal.",
      "Open Categories and set clear names, compatible ticket type and optional default team.",
      "Review affected agent grants/membership before expecting assignment or visibility changes.",
    ],
    "example":
        "“Network” can be an Internal IT category with the active Network Support default team.",
    "faqs": [
      {
        "question": "Does membership grant all actions?",
        "answer":
            "No. Stored permissions still control actions within authorized scope.",
      },
      {
        "question": "Can a category use any ticket type?",
        "answer": "The server validates compatibility.",
      },
    ],
    "links": [
      {
        "label": "Manage Teams",
        "web": "/administration?section=teams",
        "flutter": "/teams",
        "permission": "settings.manage",
        "serverOnly": false,
        "admin": true,
      },
      {
        "label": "Manage Categories",
        "web": "/administration?section=categories",
        "flutter": "/categories",
        "permission": "settings.manage",
        "serverOnly": false,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "sla-admin",
    "category": "Administrators",
    "title": "Configure SLA policies and escalation",
    "roles": ["administrator"],
    "intro": "Review targets, scope and calendars before enabling a policy.",
    "steps": [
      "Open SLA Policies and create/edit the available configuration.",
      "Set scope/type/priority/team and response/resolution business-minute targets.",
      "Review timezone, working weekdays/hours or the 24/7 option.",
      "Set approaching/breached escalation thresholds and enable the reviewed policy.",
      "Run the scheduler. Telegram escalation also needs approved destinations and an activated workflow.",
      "Inspect a new eligible cycle; existing targets/calendar remain frozen in its applied snapshot.",
    ],
    "example":
        "A High-priority policy can use a shorter reviewed response target than Low priority.",
    "faqs": [
      {
        "question": "Which policy applies?",
        "answer":
            "Team/type/priority specificity controls precedence as explained on the SLA Policies screen.",
      },
      {
        "question": "Will edits rewrite all old deadlines?",
        "answer": "No. Existing applied cycle snapshots are retained.",
      },
    ],
    "links": [
      {
        "label": "SLA Policies",
        "web": "/sla-policies",
        "flutter": "/sla-policies",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
      {
        "label": "Open Automation",
        "web": "/automation",
        "flutter": "/automation",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "reports",
    "category": "Administrators",
    "title": "Dashboard, reports and system configuration",
    "roles": ["administrator", "support_agent"],
    "intro": "Report scope differs from the loaded board page.",
    "steps": [
      "Review Dashboard KPIs, charts, recent tickets and activity.",
      "Open Reports and choose Overview, SLA, Ticket Trends or Agent views as offered.",
      "Set filters and use the relevant refresh/apply controls.",
      "Read counts/percentages in that scope and use the available export action. Detailed grouping applies only where labeled.",
      "Use Profile/Settings for supported account/display controls and only enabled, authorized mode-specific maintenance.",
    ],
    "example":
        "A board with 25 loaded cards can coexist with a report containing more matching authorized tickets.",
    "faqs": [
      {
        "question": "Are reports unscoped?",
        "answer": "No. Current authorization still scopes the data.",
      },
      {
        "question": "Can a disabled restore be used?",
        "answer":
            "No. Backup/restore depends on mode, permissions and established safety checks.",
      },
    ],
    "links": [
      {
        "label": "Open Reports",
        "web": "/reports",
        "flutter": "/reports",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
      {
        "label": "Profile & Settings",
        "web": "/settings",
        "flutter": "/profile",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "kb-search",
    "category": "Knowledge Base",
    "title": "Search articles and provide feedback",
    "roles": ["all"],
    "intro":
        "Knowledge Base access requires its read permission in Server Mode.",
    "steps": [
      "Search symptom/product keywords in Knowledge Base.",
      "Choose category and staff status filters where authorized.",
      "Open a readable article and follow the instructions.",
      "Use Helpful/Not Helpful feedback on published articles where offered.",
      "If no article matches, refine the search or submit a ticket.",
    ],
    "example":
        "Search “Wi-Fi reconnect” rather than pasting sensitive account logs.",
    "faqs": [
      {
        "question": "Why can’t I read a draft/internal article?",
        "answer": "State and visibility are permission-controlled.",
      },
      {
        "question": "Does no result mean no articles exist?",
        "answer": "It can mean no authorized article matches those filters.",
      },
    ],
    "links": [
      {
        "label": "Open Knowledge Base",
        "web": "/knowledge",
        "flutter": "/knowledge",
        "permission": "kb.read",
        "serverOnly": true,
        "admin": false,
      },
      {
        "label": "Ask the Knowledge Base",
        "web": "/ai-assistant",
        "flutter": "/ai-assistant",
        "permission": "ai.use",
        "serverOnly": true,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "kb-write",
    "category": "Knowledge Base",
    "title": "Create, publish and maintain articles",
    "roles": ["support_agent", "administrator"],
    "intro":
        "Management requires the relevant Knowledge Base write/manage grants.",
    "steps": [
      "Choose Create Article when permitted.",
      "Set available category/visibility, clear title, concise summary and actionable body.",
      "Save and review the detail, then Publish when ready and authorized.",
      "Use Edit, Unpublish or Archive for lifecycle changes.",
      "Inspect Revision History, manage categories where allowed and review reader feedback.",
    ],
    "example":
        "“Reconnect office Wi-Fi”: a short summary, prerequisites, numbered checks and escalation guidance.",
    "faqs": [
      {
        "question": "Can every agent publish?",
        "answer":
            "Only with the required grants and authorized lifecycle action.",
      },
      {
        "question": "Does viewing history restore a revision?",
        "answer":
            "No. Inspecting history is read-only; do not assume automatic restoration.",
      },
    ],
    "links": [
      {
        "label": "Open Knowledge Base",
        "web": "/knowledge",
        "flutter": "/knowledge",
        "permission": "kb.read",
        "serverOnly": true,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "ai-review",
    "category": "AI Assistant",
    "title": "Analyze, summarize and approve recommendations",
    "roles": ["support_agent", "administrator"],
    "intro": "AI provides advisory output, not unrestricted ticket mutations.",
    "steps": [
      "Open AI Insights in the desktop sidebar or mobile collapsed section.",
      "Choose Analyze Ticket or Summarize Ticket when enabled.",
      "Review pending/processing/completed/failed state and expand evidence/previous results as needed.",
      "Check category, priority and assignment recommendations; select only intended fields.",
      "Approve with the offered action and any assignment confirmation, or reject unsuitable suggestions.",
      "Regenerate outdated results; current access/version validation still applies.",
    ],
    "example":
        "Apply a valid category suggestion while leaving an incorrect priority unchecked.",
    "faqs": [
      {
        "question": "Can AI change fields without approval?",
        "answer":
            "Recommendations require approval. Automatic generation is separate.",
      },
      {
        "question": "Can AI access every ticket?",
        "answer": "Context and results follow the current user’s permissions.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
      {
        "label": "AI Configuration",
        "web": "/ai-settings",
        "flutter": "/ai-settings",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "ai-drafts",
    "category": "AI Assistant",
    "title": "Generated replies and Knowledge Base Q&A",
    "roles": ["all"],
    "intro": "Review generated text and evidence before using it.",
    "steps": [
      "Authorized staff choose Suggested Reply and an available reply style.",
      "Generate and review the draft for accuracy, tone and sensitive details.",
      "Use Draft, edit the composer and explicitly Send if appropriate.",
      "With AI access, ask a specific Knowledge Base question and inspect cited readable sources.",
      "Treat insufficient-evidence warnings seriously; visible failures may require administrator investigation.",
    ],
    "example":
        "“Which published article explains reconnecting office Wi-Fi after a password change?”",
    "faqs": [
      {
        "question": "Will Use Draft send a reply?",
        "answer": "No. It only fills the composer.",
      },
      {
        "question": "Are answers guaranteed?",
        "answer":
            "No. Verify evidence; a model response grants no extra access.",
      },
    ],
    "links": [
      {
        "label": "Open Tickets",
        "web": "/tickets",
        "flutter": "/tickets",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
      {
        "label": "Ask the Knowledge Base",
        "web": "/ai-assistant",
        "flutter": "/ai-assistant",
        "permission": "ai.use",
        "serverOnly": true,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "ai-setup",
    "category": "AI Assistant",
    "title": "Automatic analysis and local AI setup",
    "roles": ["administrator"],
    "intro":
        "Automatic analysis is optional and uses the configured local provider.",
    "steps": [
      "Review AI Configuration: enabled state, model/provider, feature switches and limits.",
      "Reuse installed Ollama/model and configure Docker-reachable provider/API URLs.",
      "Import/activate workflows 06–10, signing and error workflow 05.",
      "Run the scheduler and check provider health.",
      "Enable automatic analysis with local Ollama, AI and Classify enabled. Eligible new tickets use an available authorized user; this is not bulk reanalysis.",
      "Inspect usage, failures, callbacks and persisted results before adjusting limits.",
    ],
    "example":
        "A new eligible ticket can receive automatic comprehensive analysis; recommendations still need approval.",
    "faqs": [
      {
        "question": "Does this auto-approve changes?",
        "answer": "No. Generation and approval are separate.",
      },
      {
        "question": "Does local AI require Telegram or paid APIs?",
        "answer":
            "No. Local Ollama is independent of Telegram and paid providers.",
      },
    ],
    "links": [
      {
        "label": "AI Configuration",
        "web": "/ai-settings",
        "flutter": "/ai-settings",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
      {
        "label": "Open Automation",
        "web": "/automation",
        "flutter": "/automation",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "n8n",
    "category": "Automation",
    "title": "Set up Workflow Automation in n8n",
    "roles": ["administrator"],
    "intro":
        "Workflow Automation and AI Automation have separate feature enablement.",
    "steps": [
      "Open Automation → Setup Guide. Start dedicated TicketFlow n8n on port 5689; preserve shared port 5678.",
      "Configure matching signing credentials privately in ignored Laravel/automation environment files.",
      "Import workflow 05 first, then required workflows. Select 05 as their error workflow if IDs change.",
      "Activate production webhooks and configure the Docker-reachable Laravel URL; container localhost is not Windows localhost.",
      "Configure TicketFlow workflow switches, rules/destinations and readiness, then enable the intended external workflows.",
      "Run the scheduler and inspect Overview, Workflows and Execution History.",
    ],
    "example":
        "Routing without Telegram needs signing, networking, workflow 01 and eligible rules, but no bot token.",
    "faqs": [
      {
        "question": "Does Enabled prove connectivity?",
        "answer":
            "No. TicketFlow configuration is distinct from remote activation and recorded execution.",
      },
      {
        "question": "Should I expose the API broadly for Docker?",
        "answer": "No. Use the configured restricted networking/deployment.",
      },
    ],
    "links": [
      {
        "label": "Open Automation",
        "web": "/automation",
        "flutter": "/automation",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "flows",
    "category": "Automation",
    "title": "Routing, alerts, summaries and error handling",
    "roles": ["administrator"],
    "intro": "Enable only the workflows and destinations you intend to use.",
    "steps": [
      "01 Routing: configure ordered enabled rules, compatible scope and eligible team/agent targets; activate workflow and switch.",
      "02 Critical Alerts: configure the bot credential and approved Critical destination; activate workflow 02 and Critical switch.",
      "03 SLA Escalation: use reviewed policy/thresholds, scheduler and approved SLA destination; activate workflow 03 and switch.",
      "04 Daily Summary: configure Asia/Manila daily time, scheduler and approved Daily destination; activate workflow 04 and switch.",
      "05 Error Handler: activate and assign it to imported workflows.",
      "06–10 provide AI analysis, summary, replies, Knowledge Base Q&A and routing recommendations; configure these independently through AI Automation.",
    ],
    "example":
        "Limit a destination to selected ticket types/teams/workflows rather than every ticket.",
    "faqs": [
      {
        "question": "Will routing overwrite all assignments?",
        "answer":
            "The implemented routing path checks eligibility and assignment history.",
      },
      {
        "question": "Can ambiguous deliveries be resent blindly?",
        "answer": "No. Check the chat and execution history first.",
      },
    ],
    "links": [
      {
        "label": "Open Automation",
        "web": "/automation",
        "flutter": "/automation",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
      {
        "label": "SLA Policies",
        "web": "/sla-policies",
        "flutter": "/sla-policies",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
      {
        "label": "AI Configuration",
        "web": "/ai-settings",
        "flutter": "/ai-settings",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "telegram",
    "category": "Automation",
    "title": "Create a Telegram bot and confirm a test",
    "roles": ["administrator"],
    "intro":
        "Keep bot tokens in n8n credentials, never in ticket text or source.",
    "steps": [
      "Open verified @BotFather, send /newbot and choose display name/unique username.",
      "Store the issued token only in an n8n Telegram credential.",
      "Start the bot, or add it to a group with sending permission. Capture the numeric chat ID from an incoming n8n Telegram trigger event; remove conflicting temporary triggers.",
      "Add the exact chat ID/scopes/workflows in TicketFlow configuration. Enable and approve after verifying the recipient.",
      "Select the credential in Telegram nodes, assign error workflow 05 and activate intended workflows.",
      "Import/activate workflow 11 for Test Telegram Message. Choose an approved destination and explicitly confirm one synthetic message.",
      "Check the chat and recorded outcome. For uncertain delivery, inspect n8n before requesting another test; no automatic retries occur.",
    ],
    "example":
        "A group chat ID can be negative. Use its exact numeric value, not the bot username.",
    "faqs": [
      {
        "question": "Can Test work without workflow 11?",
        "answer": "No. Import/activate it and select its bot credential first.",
      },
      {
        "question": "Does the test send customer data?",
        "answer":
            "No. It sends a fixed synthetic connection-test message after confirmation.",
      },
      {
        "question": "What if a token was exposed?",
        "answer":
            "Revoke/regenerate it with BotFather and update n8n privately.",
      },
    ],
    "links": [
      {
        "label": "Open Automation",
        "web": "/automation",
        "flutter": "/automation",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "troubleshoot",
    "category": "Automation",
    "title": "Troubleshoot failed or missing automation",
    "roles": ["administrator"],
    "intro": "Identify the failed stage instead of repeatedly resending.",
    "steps": [
      "For unreachable UI/API, check the correct address, running services and approved network.",
      "Check dedicated n8n /healthz, production activation and Docker-reachable Laravel URL.",
      "For authentication failures, compare signing key IDs/configuration and clocks without printing secrets.",
      "For missing events, check enablement, readiness, switches, approved scope and scheduler.",
      "For AI, inspect limits, provider/model availability, executions and signed completion callbacks.",
      "Use eligible Retry only after reviewing history. Inspect the recipient chat for ambiguous delivery.",
    ],
    "example":
        "A healthy n8n endpoint alone does not prove signed dispatch, context retrieval, inference or persisted callback.",
    "faqs": [
      {
        "question": "Should I disable TLS or authentication?",
        "answer": "No. Fix configuration/networking instead.",
      },
      {
        "question": "Where are full setup instructions?",
        "answer":
            "Automation → Setup Guide keeps the configuration and n8n/Telegram instructions inside the application.",
      },
    ],
    "links": [
      {
        "label": "Open Automation",
        "web": "/automation",
        "flutter": "/automation",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
      {
        "label": "AI Configuration",
        "web": "/ai-settings",
        "flutter": "/ai-settings",
        "permission": "settings.manage",
        "serverOnly": true,
        "admin": true,
      },
    ],
    "unsupported": "",
  },
  {
    "id": "notifications",
    "category": "Getting Started",
    "title": "Notifications, profile and session safety",
    "roles": ["all"],
    "intro": "Keep access private and review authorized updates.",
    "steps": [
      "In Server Mode, open Notifications and switch All/Unread.",
      "Unread entries use tinted backgrounds, bold titles and dots. Open the ticket or mark read.",
      "Use Profile/Settings for supported account/display/password controls.",
      "Sign in again after session expiry and complete required temporary-password changes.",
      "Sign out on shared devices; use administrator reset for forgotten passwords.",
    ],
    "example": "A notification does not override current ticket access.",
    "faqs": [
      {
        "question": "Are Telegram and in-app notifications identical?",
        "answer": "No. Telegram is an optional separately approved workflow.",
      },
      {
        "question": "Can any mode restore backups?",
        "answer":
            "No. Availability depends on mode, grants and established safety checks.",
      },
    ],
    "links": [
      {
        "label": "Open Notifications",
        "web": "/notifications",
        "flutter": "/notifications",
        "permission": "",
        "serverOnly": true,
        "admin": false,
      },
      {
        "label": "Profile & Settings",
        "web": "/settings",
        "flutter": "/profile",
        "permission": "",
        "serverOnly": false,
        "admin": false,
      },
    ],
    "unsupported": "",
  },
];
