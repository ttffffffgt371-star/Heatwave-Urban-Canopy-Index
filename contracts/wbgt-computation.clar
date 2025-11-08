;; WBGT Computation Contract
;; Purpose: Wet-bulb globe temperature and nocturnal cooling deficit
;; Calculates heat stress metrics and tracks heat events

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-authorized (err u201))
(define-constant err-invalid-data (err u202))
(define-constant err-no-data (err u203))
(define-constant err-calculation-error (err u204))
(define-constant err-invalid-location (err u205))

;; Heat stress level thresholds (WBGT values * 100)
(define-constant wbgt-low u2700)       ;; 27C - Caution
(define-constant wbgt-moderate u2900)  ;; 29C - Extreme caution
(define-constant wbgt-high u3100)      ;; 31C - Danger
(define-constant wbgt-extreme u3300)   ;; 33C - Extreme danger

;; Nocturnal cooling thresholds
(define-constant normal-cooling-deficit 200)  ;; 2C expected nighttime cooling

;; Data Variables
(define-data-var calculation-count uint u0)
(define-data-var heat-event-count uint u0)

;; Data Maps

;; WBGT calculations storage
(define-map wbgt-records
  { location: (string-ascii 64), timestamp: uint }
  {
    wbgt-value: uint,           ;; WBGT * 100
    risk-level: (string-ascii 20),
    temperature: int,
    humidity: uint,
    wind-speed: uint,
    solar-radiation: uint,
    calculated-by: principal,
    block-height: uint
  }
)

;; Nocturnal cooling deficit records
(define-map nocturnal-cooling
  { location: (string-ascii 64), date: uint }  ;; date as day number
  {
    day-max-temp: int,
    night-min-temp: int,
    cooling-deficit: int,       ;; Actual cooling minus expected
    is-insufficient: bool,
    recorded-at: uint
  }
)

;; Heat event tracking
(define-map heat-events
  { location: (string-ascii 64), event-id: uint }
  {
    start-timestamp: uint,
    end-timestamp: uint,
    max-wbgt: uint,
    avg-wbgt: uint,
    duration-hours: uint,
    intensity-score: uint,      ;; Composite score of duration and intensity
    status: (string-ascii 20),  ;; "active" or "ended"
    registered-at: uint
  }
)

;; Track active heat events per location
(define-map active-heat-events
  (string-ascii 64)
  { event-id: uint, active: bool }
)

;; Location event counter
(define-map location-event-count (string-ascii 64) uint)

;; Authorized calculators
(define-map authorized-calculators principal bool)

;; Initialize
(map-set authorized-calculators contract-owner true)

;; Public Functions

;; Add authorized calculator
(define-public (add-calculator (calculator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-calculators calculator true)
    (ok true)
  )
)

;; Remove calculator
(define-public (remove-calculator (calculator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete authorized-calculators calculator)
    (ok true)
  )
)

;; Calculate and store WBGT
(define-public (calculate-wbgt
  (location (string-ascii 64))
  (timestamp uint)
  (temperature int)
  (humidity uint)
  (wind-speed uint)
  (solar-radiation uint)
)
  (let
    (
      ;; Simplified WBGT calculation
      ;; WBGT approx 0.7*Tw + 0.2*Tg + 0.1*Ta
      ;; Approximation: WBGT approx 0.567*Ta + 0.393*e + 3.94
      ;; where e = (humidity/100) * 6.105 * exp(17.27*Ta/(237.7+Ta))
      ;; Simplified for Clarity: WBGT approx temp * 0.7 + humidity adjustment
      
      (temp-component (/ (* temperature 70) 100))
      (humidity-component (/ (* (to-int humidity) 25) 100))
      (wind-adjustment (if (> wind-speed u500) -50 0))  ;; Wind > 5 m/s reduces heat stress
      (solar-adjustment (/ (to-int solar-radiation) 20))
      
      (wbgt-raw (+ (+ (+ temp-component humidity-component) wind-adjustment) solar-adjustment))
      (wbgt-value (if (< wbgt-raw 0) u0 (to-uint wbgt-raw)))
      (risk-level (determine-risk-level wbgt-value))
    )
    (asserts! (is-calculator tx-sender) err-not-authorized)
    (asserts! (> timestamp u0) err-invalid-data)
    
    ;; Store WBGT record
    (map-set wbgt-records
      { location: location, timestamp: timestamp }
      {
        wbgt-value: wbgt-value,
        risk-level: risk-level,
        temperature: temperature,
        humidity: humidity,
        wind-speed: wind-speed,
        solar-radiation: solar-radiation,
        calculated-by: tx-sender,
        block-height: stacks-block-height
      }
    )
    
    (var-set calculation-count (+ (var-get calculation-count) u1))
    
    ;; Check if this triggers a heat event
    (if (>= wbgt-value wbgt-moderate)
      (begin
        (try! (check-and-register-heat-event location timestamp wbgt-value))
        (ok wbgt-value)
      )
      (ok wbgt-value)
    )
  )
)

;; Record nocturnal cooling deficit
(define-public (record-nocturnal-cooling
  (location (string-ascii 64))
  (date uint)
  (day-max-temp int)
  (night-min-temp int)
)
  (let
    (
      (actual-cooling (- day-max-temp night-min-temp))
      (expected-cooling normal-cooling-deficit)
      (cooling-deficit (- expected-cooling actual-cooling))
      (is-insufficient (> cooling-deficit 0))
    )
    (asserts! (is-calculator tx-sender) err-not-authorized)
    
    (map-set nocturnal-cooling
      { location: location, date: date }
      {
        day-max-temp: day-max-temp,
        night-min-temp: night-min-temp,
        cooling-deficit: cooling-deficit,
        is-insufficient: is-insufficient,
        recorded-at: stacks-block-height
      }
    )
    (ok cooling-deficit)
  )
)

;; Register heat event
(define-public (register-heat-event
  (location (string-ascii 64))
  (start-timestamp uint)
  (max-wbgt uint)
)
  (let
    (
      (event-count (default-to u0 (map-get? location-event-count location)))
      (new-event-id (+ event-count u1))
    )
    (asserts! (is-calculator tx-sender) err-not-authorized)
    
    (map-set heat-events
      { location: location, event-id: new-event-id }
      {
        start-timestamp: start-timestamp,
        end-timestamp: u0,
        max-wbgt: max-wbgt,
        avg-wbgt: max-wbgt,
        duration-hours: u0,
        intensity-score: u0,
        status: "active",
        registered-at: stacks-block-height
      }
    )
    
    (map-set active-heat-events location { event-id: new-event-id, active: true })
    (map-set location-event-count location new-event-id)
    (var-set heat-event-count (+ (var-get heat-event-count) u1))
    
    (ok new-event-id)
  )
)

;; End heat event
(define-public (end-heat-event
  (location (string-ascii 64))
  (event-id uint)
  (end-timestamp uint)
  (avg-wbgt uint)
  (duration-hours uint)
)
  (let
    (
      (event (unwrap! (map-get? heat-events { location: location, event-id: event-id }) err-no-data))
      (intensity (calculate-intensity-score avg-wbgt duration-hours))
    )
    (asserts! (is-calculator tx-sender) err-not-authorized)
    (asserts! (is-eq (get status event) "active") err-invalid-data)
    
    (map-set heat-events
      { location: location, event-id: event-id }
      (merge event {
        end-timestamp: end-timestamp,
        avg-wbgt: avg-wbgt,
        duration-hours: duration-hours,
        intensity-score: intensity,
        status: "ended"
      })
    )
    
    (map-set active-heat-events location { event-id: event-id, active: false })
    (ok intensity)
  )
)

;; Read-only Functions

;; Check if calculator is authorized
(define-read-only (is-calculator (calculator principal))
  (default-to false (map-get? authorized-calculators calculator))
)

;; Get WBGT record
(define-read-only (get-wbgt-record (location (string-ascii 64)) (timestamp uint))
  (map-get? wbgt-records { location: location, timestamp: timestamp })
)

;; Get nocturnal cooling data
(define-read-only (get-nocturnal-cooling (location (string-ascii 64)) (date uint))
  (map-get? nocturnal-cooling { location: location, date: date })
)

;; Get heat event
(define-read-only (get-heat-event (location (string-ascii 64)) (event-id uint))
  (map-get? heat-events { location: location, event-id: event-id })
)

;; Get active heat event for location
(define-read-only (get-active-heat-event (location (string-ascii 64)))
  (map-get? active-heat-events location)
)

;; Get total calculations
(define-read-only (get-calculation-count)
  (ok (var-get calculation-count))
)

;; Get total heat events
(define-read-only (get-heat-event-count)
  (ok (var-get heat-event-count))
)

;; Get location event count
(define-read-only (get-location-event-count (location (string-ascii 64)))
  (ok (default-to u0 (map-get? location-event-count location)))
)

;; Private Functions

;; Determine risk level from WBGT value
(define-private (determine-risk-level (wbgt uint))
  (if (>= wbgt wbgt-extreme)
    "extreme-danger"
    (if (>= wbgt wbgt-high)
      "danger"
      (if (>= wbgt wbgt-moderate)
        "extreme-caution"
        (if (>= wbgt wbgt-low)
          "caution"
          "normal"
        )
      )
    )
  )
)

;; Calculate intensity score
(define-private (calculate-intensity-score (avg-wbgt uint) (duration uint))
  ;; Intensity = (avg-wbgt - threshold) * duration-weight
  (let
    (
      (wbgt-excess (if (> avg-wbgt wbgt-moderate) (- avg-wbgt wbgt-moderate) u0))
      (duration-factor (/ duration u6))  ;; Normalize by 6-hour blocks
    )
    (* wbgt-excess duration-factor)
  )
)

;; Check and register heat event if needed
(define-private (check-and-register-heat-event (location (string-ascii 64)) (timestamp uint) (wbgt uint))
  (let
    (
      (active-event (map-get? active-heat-events location))
    )
    (if (is-none active-event)
      (register-heat-event location timestamp wbgt)
      (ok u0)  ;; Event already active
    )
  )
)

;; title: wbgt-computation
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

