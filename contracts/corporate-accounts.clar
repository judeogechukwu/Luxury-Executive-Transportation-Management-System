;; Corporate Accounts Contract
;; Manages corporate account management and expense reporting

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u500))
(define-constant ERR-ACCOUNT-NOT-FOUND (err u501))
(define-constant ERR-ACCOUNT-ALREADY-EXISTS (err u502))
(define-constant ERR-INSUFFICIENT-BUDGET (err u503))
(define-constant ERR-APPROVAL-REQUIRED (err u504))
(define-constant ERR-INVALID-AMOUNT (err u505))
(define-constant ERR-EXPENSE-NOT-FOUND (err u506))
(define-constant ERR-ALREADY-APPROVED (err u507))
(define-constant ERR-BUDGET-EXCEEDED (err u508))
(define-constant ERR-INVALID-DEPARTMENT (err u509))
(define-constant ERR-MAX-APPROVERS-REACHED (err u510))

;; Data Variables
(define-data-var contract-active bool true)
(define-data-var next-expense-id uint u1)
(define-data-var next-account-id uint u1)
(define-data-var approval-threshold uint u1000) ;; Amount requiring approval
(define-data-var max-approvers uint u10)

;; Account Status Constants
(define-constant STATUS-ACTIVE "active")
(define-constant STATUS-SUSPENDED "suspended")
(define-constant STATUS-CLOSED "closed")
(define-constant STATUS-PENDING "pending")

;; Expense Status Constants
(define-constant EXPENSE-PENDING "pending")
(define-constant EXPENSE-APPROVED "approved")
(define-constant EXPENSE-REJECTED "rejected")
(define-constant EXPENSE-PAID "paid")

;; Approval Levels
(define-constant APPROVAL-NONE u0)
(define-constant APPROVAL-SUPERVISOR u1)
(define-constant APPROVAL-MANAGER u2)
(define-constant APPROVAL-DIRECTOR u3)
(define-constant APPROVAL-EXECUTIVE u4)

;; Data Maps
(define-map corporate-accounts
  { account-id: uint }
  {
    company-name: (string-ascii 200),
    account-number: (string-ascii 50),
    billing-address: (string-ascii 300),
    primary-contact: principal,
    status: (string-ascii 20),
    credit-limit: uint,
    current-balance: uint,
    monthly-budget: uint,
    spent-this-month: uint,
    payment-terms: uint,
    created-date: uint,
    last-payment: uint,
    auto-approval-limit: uint,
    preferred-service-level: (string-ascii 20)
  }
)

(define-map departments
  { account-id: uint, department-id: (string-ascii 50) }
  {
    department-name: (string-ascii 100),
    cost-center: (string-ascii 50),
    monthly-budget: uint,
    spent-this-month: uint,
    manager: principal,
    approval-limit: uint,
    active: bool
  }
)

(define-map employees
  { employee-id: principal }
  {
    account-id: uint,
    department-id: (string-ascii 50),
    employee-name: (string-ascii 100),
    title: (string-ascii 100),
    spending-limit: uint,
    approval-level: uint,
    active: bool,
    hire-date: uint,
    last-booking: uint
  }
)

(define-map expenses
  { expense-id: uint }
  {
    account-id: uint,
    employee-id: principal,
    department-id: (string-ascii 50),
    booking-id: uint,
    amount: uint,
    description: (string-ascii 300),
    expense-date: uint,
    status: (string-ascii 20),
    submitted-by: principal,
    submitted-date: uint,
    approved-by: (optional principal),
    approved-date: uint,
    rejection-reason: (string-ascii 200),
    cost-center: (string-ascii 50),
    project-code: (string-ascii 50)
  }
)

(define-map approval-workflows
  { account-id: uint }
  {
    workflow-name: (string-ascii 100),
    approval-levels: (list 5 {
      level: uint,
      amount-threshold: uint,
      required-approvers: uint,
      approver-roles: (list 5 (string-ascii 50))
    }),
    auto-approval-enabled: bool,
    escalation-timeout: uint
  }
)

(define-map authorized-approvers
  { account-id: uint, approver: principal }
  {
    approval-level: uint,
    department-restrictions: (list 10 (string-ascii 50)),
    spending-limit: uint,
    active: bool,
    appointed-date: uint
  }
)

(define-map expense-approvals
  { expense-id: uint }
  {
    required-approvals: uint,
    received-approvals: uint,
    approvers: (list 10 {
      approver: principal,
      approval-date: uint,
      comments: (string-ascii 200)
    }),
    pending-approvers: (list 10 principal),
    escalated: bool,
    escalation-date: uint
  }
)

(define-map monthly-reports
  { account-id: uint, year: uint, month: uint }
  {
    total-expenses: uint,
    total-bookings: uint,
    department-breakdown: (list 20 {
      department-id: (string-ascii 50),
      amount: uint,
      booking-count: uint
    }),
    top-employees: (list 10 {
      employee-id: principal,
      amount: uint,
      booking-count: uint
    }),
    service-level-breakdown: (list 5 {
      service-level: (string-ascii 20),
      amount: uint,
      booking-count: uint
    }),
    report-generated: uint
  }
)

(define-map budget-alerts
  { account-id: uint }
  {
    alerts: (list 20 {
      alert-type: (string-ascii 50),
      threshold-percentage: uint,
      triggered-date: uint,
      resolved: bool,
      department-id: (optional (string-ascii 50))
    })
  }
)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-account-contact (account-id uint))
  (let ((account (map-get? corporate-accounts { account-id: account-id })))
    (match account
      account-data (is-eq tx-sender (get primary-contact account-data))
      false)
  )
)

(define-private (is-authorized-approver (account-id uint))
  (or (is-contract-owner)
      (is-account-contact account-id)
      (default-to false (get active (map-get? authorized-approvers { account-id: account-id, approver: tx-sender })))
  )
)

(define-private (can-approve-amount (account-id uint) (amount uint))
  (let ((approver-data (map-get? authorized-approvers { account-id: account-id, approver: tx-sender })))
    (match approver-data
      data (>= (get spending-limit data) amount)
      false)
  )
)

;; Validation Functions
(define-private (is-valid-account-status (status (string-ascii 20)))
  (or (is-eq status STATUS-ACTIVE)
      (is-eq status STATUS-SUSPENDED)
      (is-eq status STATUS-CLOSED)
      (is-eq status STATUS-PENDING))
)

(define-private (is-valid-expense-status (status (string-ascii 20)))
  (or (is-eq status EXPENSE-PENDING)
      (is-eq status EXPENSE-APPROVED)
      (is-eq status EXPENSE-REJECTED)
      (is-eq status EXPENSE-PAID))
)

(define-private (is-within-budget (account-id uint) (department-id (string-ascii 50)) (amount uint))
  (let ((account (unwrap-panic (map-get? corporate-accounts { account-id: account-id })))
        (department (map-get? departments { account-id: account-id, department-id: department-id })))

    (and
      ;; Check account budget
      (<= (+ (get spent-this-month account) amount) (get monthly-budget account))
      ;; Check department budget if exists
      (match department
        dept-data (<= (+ (get spent-this-month dept-data) amount) (get monthly-budget dept-data))
        true))
  )
)

;; Core Corporate Account Functions
(define-public (create-corporate-account
  (company-name (string-ascii 200))
  (account-number (string-ascii 50))
  (billing-address (string-ascii 300))
  (primary-contact principal)
  (credit-limit uint)
  (monthly-budget uint)
  (payment-terms uint))

  (let ((account-id (var-get next-account-id))
        (current-time (unwrap-panic (get-block-info? time (- block-height u1)))))

    ;; Validate inputs
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> credit-limit u0) ERR-INVALID-AMOUNT)
    (asserts! (> monthly-budget u0) ERR-INVALID-AMOUNT)

    ;; Create account
    (map-set corporate-accounts
      { account-id: account-id }
      {
        company-name: company-name,
        account-number: account-number,
        billing-address: billing-address,
        primary-contact: primary-contact,
        status: STATUS-ACTIVE,
        credit-limit: credit-limit,
        current-balance: u0,
        monthly-budget: monthly-budget,
        spent-this-month: u0,
        payment-terms: payment-terms,
        created-date: current-time,
        last-payment: u0,
        auto-approval-limit: u500,
        preferred-service-level: "standard"
      }
    )

    ;; Initialize default approval workflow
    (map-set approval-workflows
      { account-id: account-id }
      {
        workflow-name: "Standard Approval",
        approval-levels: (list
          { level: u1, amount-threshold: u500, required-approvers: u1, approver-roles: (list "supervisor") }
          { level: u2, amount-threshold: u2000, required-approvers: u1, approver-roles: (list "manager") }
          { level: u3, amount-threshold: u10000, required-approvers: u2, approver-roles: (list "director" "finance") }
        ),
        auto-approval-enabled: true,
        escalation-timeout: u86400 ;; 24 hours
      }
    )

    ;; Initialize budget alerts
    (map-set budget-alerts
      { account-id: account-id }
      { alerts: (list) }
    )

    ;; Increment account ID
    (var-set next-account-id (+ account-id u1))

    (ok account-id)
  )
)

(define-public (add-department
  (account-id uint)
  (department-id (string-ascii 50))
  (department-name (string-ascii 100))
  (cost-center (string-ascii 50))
  (monthly-budget uint)
  (manager principal)
  (approval-limit uint))

  (let ((account (unwrap! (map-get? corporate-accounts { account-id: account-id }) ERR-ACCOUNT-NOT-FOUND)))

    ;; Authorization check
    (asserts! (or (is-contract-owner) (is-account-contact account-id)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status account) STATUS-ACTIVE) ERR-NOT-AUTHORIZED)
    (asserts! (> monthly-budget u0) ERR-INVALID-AMOUNT)

    ;; Create department
    (map-set departments
      { account-id: account-id, department-id: department-id }
      {
        department-name: department-name,
        cost-center: cost-center,
        monthly-budget: monthly-budget,
        spent-this-month: u0,
        manager: manager,
        approval-limit: approval-limit,
        active: true
      }
    )

    (ok true)
  )
)

(define-public (add-employee
  (employee-id principal)
  (account-id uint)
  (department-id (string-ascii 50))
  (employee-name (string-ascii 100))
  (title (string-ascii 100))
  (spending-limit uint)
  (approval-level uint))

  (let ((account (unwrap! (map-get? corporate-accounts { account-id: account-id }) ERR-ACCOUNT-NOT-FOUND))
        (department (unwrap! (map-get? departments { account-id: account-id, department-id: department-id }) ERR-INVALID-DEPARTMENT))
        (current-time (unwrap-panic (get-block-info? time (- block-height u1)))))

    ;; Authorization check
    (asserts! (or (is-contract-owner) (is-account-contact account-id)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status account) STATUS-ACTIVE) ERR-NOT-AUTHORIZED)
    (asserts! (get active department) ERR-INVALID-DEPARTMENT)

    ;; Create employee record
    (map-set employees
      { employee-id: employee-id }
      {
        account-id: account-id,
        department-id: department-id,
        employee-name: employee-name,
        title: title,
        spending-limit: spending-limit,
        approval-level: approval-level,
        active: true,
        hire-date: current-time,
        last-booking: u0
      }
    )

    (ok true)
  )
)

(define-public (submit-expense
  (account-id uint)
  (booking-id uint)
  (amount uint)
  (description (string-ascii 300))
  (cost-center (string-ascii 50))
  (project-code (string-ascii 50)))

  (let ((employee (unwrap! (map-get? employees { employee-id: tx-sender }) ERR-NOT-AUTHORIZED))
        (account (unwrap! (map-get? corporate-accounts { account-id: account-id }) ERR-ACCOUNT-NOT-FOUND))
        (expense-id (var-get next-expense-id))
        (current-time (unwrap-panic (get-block-info? time (- block-height u1)))))

    ;; Validate employee belongs to account
    (asserts! (is-eq (get account-id employee) account-id) ERR-NOT-AUTHORIZED)
    (asserts! (get active employee) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)

    ;; Check spending limits
    (asserts! (<= amount (get spending-limit employee)) ERR-INSUFFICIENT-BUDGET)
    (asserts! (is-within-budget account-id (get department-id employee) amount) ERR-BUDGET-EXCEEDED)

    ;; Create expense record
    (map-set expenses
      { expense-id: expense-id }
      {
        account-id: account-id,
        employee-id: tx-sender,
        department-id: (get department-id employee),
        booking-id: booking-id,
        amount: amount,
        description: description,
        expense-date: current-time,
        status: (if (<= amount (get auto-approval-limit account)) EXPENSE-APPROVED EXPENSE-PENDING),
        submitted-by: tx-sender,
        submitted-date: current-time,
        approved-by: (if (<= amount (get auto-approval-limit account)) (some tx-sender) none),
        approved-date: (if (<= amount (get auto-approval-limit account)) current-time u0),
        rejection-reason: "",
        cost-center: cost-center,
        project-code: project-code
      }
    )

    ;; If requires approval, set up approval workflow
    (if (> amount (get auto-approval-limit account))
      (unwrap-panic (initiate-approval-workflow expense-id account-id amount))
      (unwrap-panic (process-approved-expense expense-id)))

    ;; Increment expense ID
    (var-set next-expense-id (+ expense-id u1))

    (ok expense-id)
  )
)

(define-public (approve-expense (expense-id uint) (comments (string-ascii 200)))
  (let ((expense (unwrap! (map-get? expenses { expense-id: expense-id }) ERR-EXPENSE-NOT-FOUND))
        (current-time (unwrap-panic (get-block-info? time (- block-height u1)))))

    ;; Authorization check
    (asserts! (is-authorized-approver (get account-id expense)) ERR-NOT-AUTHORIZED)
    (asserts! (can-approve-amount (get account-id expense) (get amount expense)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status expense) EXPENSE-PENDING) ERR-ALREADY-APPROVED)

    ;; Update expense status
    (map-set expenses
      { expense-id: expense-id }
      (merge expense {
        status: EXPENSE-APPROVED,
        approved-by: (some tx-sender),
        approved-date: current-time
      })
    )

    ;; Process approved expense
    (unwrap-panic (process-approved-expense expense-id))

    ;; Update approval record
    (let ((approval-data (default-to {
      required-approvals: u1,
      received-approvals: u0,
      approvers: (list),
      pending-approvers: (list),
      escalated: false,
      escalation-date: u0
    } (map-get? expense-approvals { expense-id: expense-id }))))

      (map-set expense-approvals
        { expense-id: expense-id }
        (merge approval-data {
          received-approvals: (+ (get received-approvals approval-data) u1),
          approvers: (unwrap-panic (as-max-len? (append (get approvers approval-data) {
            approver: tx-sender,
            approval-date: current-time,
            comments: comments
          }) u10))
        })
      )
    )

    (ok true)
  )
)

(define-public (reject-expense (expense-id uint) (reason (string-ascii 200)))
  (let ((expense (unwrap! (map-get? expenses { expense-id: expense-id }) ERR-EXPENSE-NOT-FOUND)))

    ;; Authorization check
    (asserts! (is-authorized-approver (get account-id expense)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status expense) EXPENSE-PENDING) ERR-ALREADY-APPROVED)

    ;; Update expense status
    (map-set expenses
      { expense-id: expense-id }
      (merge expense {
        status: EXPENSE-REJECTED,
        rejection-reason: reason
      })
    )

    (ok true)
  )
)

;; Helper Functions
(define-private (initiate-approval-workflow (expense-id uint) (account-id uint) (amount uint))
  (let ((workflow (map-get? approval-workflows { account-id: account-id })))
    (match workflow
      workflow-data (begin
        (map-set expense-approvals
          { expense-id: expense-id }
          {
            required-approvals: u1,
            received-approvals: u0,
            approvers: (list),
            pending-approvers: (list), ;; Would populate with actual approvers
            escalated: false,
            escalation-date: u0
          }
        )
        (ok true))
      (ok true))
  )
)

(define-private (process-approved-expense (expense-id uint))
  (let ((expense (unwrap-panic (map-get? expenses { expense-id: expense-id }))))

    ;; Update account spending
    (let ((account (unwrap-panic (map-get? corporate-accounts { account-id: (get account-id expense) }))))
      (map-set corporate-accounts
        { account-id: (get account-id expense) }
        (merge account {
          spent-this-month: (+ (get spent-this-month account) (get amount expense)),
          current-balance: (+ (get current-balance account) (get amount expense))
        })
      )
    )

    ;; Update department spending
    (let ((department (map-get? departments { account-id: (get account-id expense), department-id: (get department-id expense) })))
      (match department
        dept-data (map-set departments
          { account-id: (get account-id expense), department-id: (get department-id expense) }
          (merge dept-data {
            spent-this-month: (+ (get spent-this-month dept-data) (get amount expense))
          }))
        true)
    )

    ;; Check for budget alerts
    (unwrap-panic (check-budget-thresholds (get account-id expense)))

    (ok true)
  )
)

(define-private (check-budget-thresholds (account-id uint))
  (let ((account (unwrap-panic (map-get? corporate-accounts { account-id: account-id }))))

    ;; Check if spending exceeds 80% of budget
    ;; Fixed type mismatch by ensuring both arms return (ok true)
    (if (>= (* (get spent-this-month account) u100) (* (get monthly-budget account) u80))
      (begin
        (unwrap-panic (create-budget-alert account-id "budget-warning" u80 none))
        (ok true))
      (ok true))
  )
)

(define-private (create-budget-alert (account-id uint) (alert-type (string-ascii 50)) (threshold uint) (department-id (optional (string-ascii 50))))
  (let ((current-alerts (default-to { alerts: (list) } (map-get? budget-alerts { account-id: account-id })))
        (current-time (unwrap-panic (get-block-info? time (- block-height u1)))))

    (let ((new-alert {
      alert-type: alert-type,
      threshold-percentage: threshold,
      triggered-date: current-time,
      resolved: false,
      department-id: department-id
    }))

      (map-set budget-alerts
        { account-id: account-id }
        {
          alerts: (unwrap-panic (as-max-len? (append (get alerts current-alerts) new-alert) u20))
        }
      )

      (ok true)
    )
  )
)

;; Administrative Functions
(define-public (add-authorized-approver
  (account-id uint)
  (approver principal)
  (approval-level uint)
  (spending-limit uint))

  (let ((current-time (unwrap-panic (get-block-info? time (- block-height u1)))))

    ;; Authorization check
    (asserts! (or (is-contract-owner) (is-account-contact account-id)) ERR-NOT-AUTHORIZED)

    (map-set authorized-approvers
      { account-id: account-id, approver: approver }
      {
        approval-level: approval-level,
        department-restrictions: (list),
        spending-limit: spending-limit,
        active: true,
        appointed-date: current-time
      }
    )

    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-corporate-account (account-id uint))
  (map-get? corporate-accounts { account-id: account-id })
)

(define-read-only (get-department (account-id uint) (department-id (string-ascii 50)))
  (map-get? departments { account-id: account-id, department-id: department-id })
)

(define-read-only (get-employee (employee-id principal))
  (map-get? employees { employee-id: employee-id })
)

(define-read-only (get-expense (expense-id uint))
  (map-get? expenses { expense-id: expense-id })
)

(define-read-only (get-budget-alerts (account-id uint))
  (map-get? budget-alerts { account-id: account-id })
)

(define-read-only (get-monthly-report (account-id uint) (year uint) (month uint))
  (map-get? monthly-reports { account-id: account-id, year: year, month: month })
)

(define-read-only (is-approver-authorized (account-id uint) (approver principal))
  (default-to false (get active (map-get? authorized-approvers { account-id: account-id, approver: approver })))
)
