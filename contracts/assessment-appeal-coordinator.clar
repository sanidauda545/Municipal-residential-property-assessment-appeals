;; Assessment Appeal Coordinator Contract
;; Process appeal applications, schedule hearings, coordinate evidence review, document decisions, and resolve valuation disputes

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-APPEAL (err u201))
(define-constant ERR-APPEAL-NOT-FOUND (err u202))
(define-constant ERR-HEARING-NOT-FOUND (err u203))
(define-constant ERR-INVALID-STATUS (err u204))
(define-constant ERR-ALREADY-DECIDED (err u205))
(define-constant ERR-HEARING-NOT-SCHEDULED (err u206))
(define-constant ERR-INVALID-VALUATION (err u207))
(define-constant ERR-EVIDENCE-NOT-FOUND (err u208))
(define-constant ERR-SETTLEMENT-EXISTS (err u209))

;; Appeal Status Constants
(define-constant STATUS-PENDING u1)
(define-constant STATUS-HEARING-SCHEDULED u2)
(define-constant STATUS-UNDER-REVIEW u3)
(define-constant STATUS-DECIDED u4)
(define-constant STATUS-SETTLED u5)
(define-constant STATUS-WITHDRAWN u6)

;; Decision Outcomes
(define-constant OUTCOME-APPROVED u1)
(define-constant OUTCOME-PARTIALLY-APPROVED u2)
(define-constant OUTCOME-DENIED u3)

;; Data Variables
(define-data-var next-appeal-id uint u1)
(define-data-var next-hearing-id uint u1)
(define-data-var next-evidence-id uint u1)
(define-data-var total-appeals uint u0)
(define-data-var total-hearings uint u0)
(define-data-var appeals-approved uint u0)
(define-data-var appeals-denied uint u0)

;; Data Maps
(define-map HearingOfficers principal bool)
(define-map Assessors principal bool)

(define-map Appeals
    uint
    {
        property-id: (string-ascii 50),
        owner: principal,
        current-assessment: uint,
        requested-assessment: uint,
        appeal-grounds: (string-ascii 200),
        filed-at: uint,
        status: uint,
        assigned-officer: (optional principal)
    }
)

(define-map Hearings
    uint
    {
        appeal-id: uint,
        scheduled-date: uint,
        location: (string-ascii 100),
        hearing-officer: principal,
        attended-by-owner: bool,
        attended-by-assessor: bool,
        completed: bool,
        notes: (string-ascii 500)
    }
)

(define-map EvidenceSubmissions
    uint
    {
        appeal-id: uint,
        submitted-by: principal,
        evidence-type: (string-ascii 50),
        description: (string-ascii 200),
        submitted-at: uint,
        reviewed: bool
    }
)

(define-map Decisions
    uint
    {
        appeal-id: uint,
        hearing-id: uint,
        outcome: uint,
        final-assessment: uint,
        decision-date: uint,
        rationale: (string-ascii 500),
        decided-by: principal
    }
)

(define-map Settlements
    uint
    {
        appeal-id: uint,
        agreed-assessment: uint,
        owner-accepted: bool,
        assessor-accepted: bool,
        settlement-date: uint,
        terms: (string-ascii 300)
    }
)

(define-map AppealHearingMap uint uint)
(define-map AppealEvidenceCount uint uint)

;; Authorization Functions
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-hearing-officer (officer principal))
    (default-to false (map-get? HearingOfficers officer))
)

(define-private (is-assessor (assessor principal))
    (default-to false (map-get? Assessors assessor))
)

(define-public (register-hearing-officer (officer principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (ok (map-set HearingOfficers officer true))
    )
)

(define-public (register-assessor (assessor principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (ok (map-set Assessors assessor true))
    )
)

(define-public (revoke-hearing-officer (officer principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (ok (map-set HearingOfficers officer false))
    )
)

;; Appeal Management Functions
(define-public (file-appeal
    (property-id (string-ascii 50))
    (current-assessment uint)
    (requested-assessment uint)
    (grounds (string-ascii 200)))
    (let
        (
            (appeal-id (var-get next-appeal-id))
        )
        (asserts! (> current-assessment u0) ERR-INVALID-VALUATION)
        (asserts! (> requested-assessment u0) ERR-INVALID-VALUATION)
        (asserts! (< requested-assessment current-assessment) ERR-INVALID-APPEAL)
        
        (map-set Appeals appeal-id
            {
                property-id: property-id,
                owner: tx-sender,
                current-assessment: current-assessment,
                requested-assessment: requested-assessment,
                appeal-grounds: grounds,
                filed-at: block-height,
                status: STATUS-PENDING,
                assigned-officer: none
            }
        )
        
        (var-set next-appeal-id (+ appeal-id u1))
        (var-set total-appeals (+ (var-get total-appeals) u1))
        (ok appeal-id)
    )
)

(define-public (assign-hearing-officer (appeal-id uint) (officer principal))
    (let
        (
            (appeal (unwrap! (map-get? Appeals appeal-id) ERR-APPEAL-NOT-FOUND))
        )
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (is-hearing-officer officer) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status appeal) STATUS-PENDING) ERR-INVALID-STATUS)
        
        (ok (map-set Appeals appeal-id
            (merge appeal { assigned-officer: (some officer) })
        ))
    )
)

(define-public (withdraw-appeal (appeal-id uint))
    (let
        (
            (appeal (unwrap! (map-get? Appeals appeal-id) ERR-APPEAL-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get owner appeal)) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq (get status appeal) STATUS-DECIDED)) ERR-ALREADY-DECIDED)
        
        (ok (map-set Appeals appeal-id
            (merge appeal { status: STATUS-WITHDRAWN })
        ))
    )
)

;; Hearing Management Functions
(define-public (schedule-hearing
    (appeal-id uint)
    (scheduled-date uint)
    (location (string-ascii 100)))
    (let
        (
            (appeal (unwrap! (map-get? Appeals appeal-id) ERR-APPEAL-NOT-FOUND))
            (hearing-id (var-get next-hearing-id))
            (officer (unwrap! (get assigned-officer appeal) ERR-NOT-AUTHORIZED))
        )
        (asserts! (is-hearing-officer tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status appeal) STATUS-PENDING) ERR-INVALID-STATUS)
        
        (map-set Hearings hearing-id
            {
                appeal-id: appeal-id,
                scheduled-date: scheduled-date,
                location: location,
                hearing-officer: officer,
                attended-by-owner: false,
                attended-by-assessor: false,
                completed: false,
                notes: ""
            }
        )
        
        (map-set Appeals appeal-id
            (merge appeal { status: STATUS-HEARING-SCHEDULED })
        )
        
        (map-set AppealHearingMap appeal-id hearing-id)
        (var-set next-hearing-id (+ hearing-id u1))
        (var-set total-hearings (+ (var-get total-hearings) u1))
        (ok hearing-id)
    )
)

(define-public (record-attendance
    (hearing-id uint)
    (owner-attended bool)
    (assessor-attended bool))
    (let
        (
            (hearing (unwrap! (map-get? Hearings hearing-id) ERR-HEARING-NOT-FOUND))
        )
        (asserts! (is-hearing-officer tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (get completed hearing)) ERR-INVALID-STATUS)
        
        (ok (map-set Hearings hearing-id
            (merge hearing {
                attended-by-owner: owner-attended,
                attended-by-assessor: assessor-attended
            })
        ))
    )
)

(define-public (complete-hearing (hearing-id uint) (notes (string-ascii 500)))
    (let
        (
            (hearing (unwrap! (map-get? Hearings hearing-id) ERR-HEARING-NOT-FOUND))
            (appeal-id (get appeal-id hearing))
            (appeal (unwrap! (map-get? Appeals appeal-id) ERR-APPEAL-NOT-FOUND))
        )
        (asserts! (is-hearing-officer tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (get completed hearing)) ERR-INVALID-STATUS)
        
        (map-set Hearings hearing-id
            (merge hearing {
                completed: true,
                notes: notes
            })
        )
        
        (ok (map-set Appeals appeal-id
            (merge appeal { status: STATUS-UNDER-REVIEW })
        ))
    )
)

;; Evidence Management Functions
(define-public (submit-evidence
    (appeal-id uint)
    (evidence-type (string-ascii 50))
    (description (string-ascii 200)))
    (let
        (
            (appeal (unwrap! (map-get? Appeals appeal-id) ERR-APPEAL-NOT-FOUND))
            (evidence-id (var-get next-evidence-id))
            (current-count (default-to u0 (map-get? AppealEvidenceCount appeal-id)))
        )
        (asserts! 
            (or (is-eq tx-sender (get owner appeal))
                (is-assessor tx-sender))
            ERR-NOT-AUTHORIZED
        )
        
        (map-set EvidenceSubmissions evidence-id
            {
                appeal-id: appeal-id,
                submitted-by: tx-sender,
                evidence-type: evidence-type,
                description: description,
                submitted-at: block-height,
                reviewed: false
            }
        )
        
        (map-set AppealEvidenceCount appeal-id (+ current-count u1))
        (var-set next-evidence-id (+ evidence-id u1))
        (ok evidence-id)
    )
)

(define-public (mark-evidence-reviewed (evidence-id uint))
    (let
        (
            (evidence (unwrap! (map-get? EvidenceSubmissions evidence-id) ERR-EVIDENCE-NOT-FOUND))
        )
        (asserts! (is-hearing-officer tx-sender) ERR-NOT-AUTHORIZED)
        
        (ok (map-set EvidenceSubmissions evidence-id
            (merge evidence { reviewed: true })
        ))
    )
)

;; Decision Functions
(define-public (issue-decision
    (appeal-id uint)
    (outcome uint)
    (final-assessment uint)
    (rationale (string-ascii 500)))
    (let
        (
            (appeal (unwrap! (map-get? Appeals appeal-id) ERR-APPEAL-NOT-FOUND))
            (hearing-id (unwrap! (map-get? AppealHearingMap appeal-id) ERR-HEARING-NOT-SCHEDULED))
            (hearing (unwrap! (map-get? Hearings hearing-id) ERR-HEARING-NOT-FOUND))
        )
        (asserts! (is-hearing-officer tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status appeal) STATUS-UNDER-REVIEW) ERR-INVALID-STATUS)
        (asserts! (get completed hearing) ERR-INVALID-STATUS)
        (asserts! (> final-assessment u0) ERR-INVALID-VALUATION)
        (asserts! (<= final-assessment (get current-assessment appeal)) ERR-INVALID-VALUATION)
        
        (map-set Decisions appeal-id
            {
                appeal-id: appeal-id,
                hearing-id: hearing-id,
                outcome: outcome,
                final-assessment: final-assessment,
                decision-date: block-height,
                rationale: rationale,
                decided-by: tx-sender
            }
        )
        
        (map-set Appeals appeal-id
            (merge appeal { status: STATUS-DECIDED })
        )
        
        (if (is-eq outcome OUTCOME-APPROVED)
            (var-set appeals-approved (+ (var-get appeals-approved) u1))
            (var-set appeals-denied (+ (var-get appeals-denied) u1))
        )
        
        (ok true)
    )
)

;; Settlement Functions
(define-public (propose-settlement
    (appeal-id uint)
    (agreed-assessment uint)
    (terms (string-ascii 300)))
    (let
        (
            (appeal (unwrap! (map-get? Appeals appeal-id) ERR-APPEAL-NOT-FOUND))
        )
        (asserts! (is-assessor tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq (get status appeal) STATUS-DECIDED)) ERR-ALREADY-DECIDED)
        (asserts! (is-none (map-get? Settlements appeal-id)) ERR-SETTLEMENT-EXISTS)
        (asserts! (> agreed-assessment u0) ERR-INVALID-VALUATION)
        
        (ok (map-set Settlements appeal-id
            {
                appeal-id: appeal-id,
                agreed-assessment: agreed-assessment,
                owner-accepted: false,
                assessor-accepted: true,
                settlement-date: block-height,
                terms: terms
            }
        ))
    )
)

(define-public (accept-settlement (appeal-id uint))
    (let
        (
            (appeal (unwrap! (map-get? Appeals appeal-id) ERR-APPEAL-NOT-FOUND))
            (settlement (unwrap! (map-get? Settlements appeal-id) ERR-APPEAL-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get owner appeal)) ERR-NOT-AUTHORIZED)
        
        (map-set Settlements appeal-id
            (merge settlement { owner-accepted: true })
        )
        
        (ok (map-set Appeals appeal-id
            (merge appeal { status: STATUS-SETTLED })
        ))
    )
)

;; Read-Only Functions
(define-read-only (get-appeal-info (appeal-id uint))
    (map-get? Appeals appeal-id)
)

(define-read-only (get-hearing-info (hearing-id uint))
    (map-get? Hearings hearing-id)
)

(define-read-only (get-evidence-info (evidence-id uint))
    (map-get? EvidenceSubmissions evidence-id)
)

(define-read-only (get-decision-info (appeal-id uint))
    (map-get? Decisions appeal-id)
)

(define-read-only (get-settlement-info (appeal-id uint))
    (map-get? Settlements appeal-id)
)

(define-read-only (get-appeal-hearing (appeal-id uint))
    (map-get? AppealHearingMap appeal-id)
)

(define-read-only (get-evidence-count (appeal-id uint))
    (ok (default-to u0 (map-get? AppealEvidenceCount appeal-id)))
)

(define-read-only (get-total-appeals)
    (ok (var-get total-appeals))
)

(define-read-only (get-total-hearings)
    (ok (var-get total-hearings))
)

(define-read-only (get-appeals-approved)
    (ok (var-get appeals-approved))
)

(define-read-only (get-appeals-denied)
    (ok (var-get appeals-denied))
)

(define-read-only (check-hearing-officer (officer principal))
    (ok (is-hearing-officer officer))
)

(define-read-only (check-assessor (assessor principal))
    (ok (is-assessor assessor))
)

