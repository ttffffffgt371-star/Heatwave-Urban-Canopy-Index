;; Meteorology Oracle Contract
;; Purpose: ERA5/LST ingestion, humidity and wind reanalysis
;; Handles meteorological data submission and retrieval for heat stress assessment

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-invalid-data (err u102))
(define-constant err-data-exists (err u103))
(define-constant err-no-data (err u104))
(define-constant err-invalid-timestamp (err u105))

;; Data Variables
(define-data-var oracle-count uint u0)

;; Data Maps
;; Authorized oracles who can submit meteorological data
(define-map authorized-oracles principal bool)

;; Meteorological data storage: location -> timestamp -> data
(define-map weather-data
  { location: (string-ascii 64), timestamp: uint }
  {
    temperature: int,        ;; Temperature in Celsius * 100 (e.g., 2550 = 25.50C)
    humidity: uint,          ;; Relative humidity percentage (0-100)
    wind-speed: uint,        ;; Wind speed in m/s * 100
    solar-radiation: uint,   ;; Solar radiation in W/m2
    lst-reading: int,        ;; Land Surface Temperature * 100
    pressure: uint,          ;; Atmospheric pressure in hPa
    submitter: principal,
    block-height: uint
  }
)

;; Track locations with data
(define-map location-registry (string-ascii 64) bool)

;; Location metadata
(define-map location-info
  (string-ascii 64)
  {
    latitude: int,    ;; Latitude * 1000000
    longitude: int,   ;; Longitude * 1000000
    altitude: int,    ;; Altitude in meters
    active: bool
  }
)

;; Public Functions

;; Initialize contract owner as first oracle
(map-set authorized-oracles contract-owner true)
(var-set oracle-count u1)

;; Add a new authorized oracle (owner only)
(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorized-oracles oracle)) err-data-exists)
    (map-set authorized-oracles oracle true)
    (var-set oracle-count (+ (var-get oracle-count) u1))
    (ok true)
  )
)

;; Remove an oracle (owner only)
(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? authorized-oracles oracle)) err-no-data)
    (map-delete authorized-oracles oracle)
    (var-set oracle-count (- (var-get oracle-count) u1))
    (ok true)
  )
)

;; Register a new location
(define-public (register-location 
  (location (string-ascii 64))
  (latitude int)
  (longitude int)
  (altitude int)
)
  (begin
    (asserts! (is-authorized tx-sender) err-not-authorized)
    (asserts! (and (>= latitude (* -90 1000000)) (<= latitude (* 90 1000000))) err-invalid-data)
    (asserts! (and (>= longitude (* -180 1000000)) (<= longitude (* 180 1000000))) err-invalid-data)
    (map-set location-info location {
      latitude: latitude,
      longitude: longitude,
      altitude: altitude,
      active: true
    })
    (map-set location-registry location true)
    (ok true)
  )
)

;; Submit meteorological data
(define-public (submit-weather-data
  (location (string-ascii 64))
  (timestamp uint)
  (temperature int)
  (humidity uint)
  (wind-speed uint)
  (solar-radiation uint)
  (lst-reading int)
  (pressure uint)
)
  (begin
    (asserts! (is-authorized tx-sender) err-not-authorized)
    (asserts! (> timestamp u0) err-invalid-timestamp)
    (asserts! (<= humidity u100) err-invalid-data)
    (asserts! (> pressure u0) err-invalid-data)
    
    ;; Check if location is registered
    (asserts! (default-to false (map-get? location-registry location)) err-invalid-data)
    
    ;; Store weather data
    (map-set weather-data
      { location: location, timestamp: timestamp }
      {
        temperature: temperature,
        humidity: humidity,
        wind-speed: wind-speed,
        solar-radiation: solar-radiation,
        lst-reading: lst-reading,
        pressure: pressure,
        submitter: tx-sender,
        block-height: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Update location status
(define-public (toggle-location-status (location (string-ascii 64)))
  (let
    (
      (current-info (unwrap! (map-get? location-info location) err-no-data))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set location-info location
      (merge current-info { active: (not (get active current-info)) })
    )
    (ok true)
  )
)

;; Read-only Functions

;; Check if principal is authorized oracle
(define-read-only (is-authorized (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

;; Get weather data for location and timestamp
(define-read-only (get-weather-data (location (string-ascii 64)) (timestamp uint))
  (map-get? weather-data { location: location, timestamp: timestamp })
)

;; Get location information
(define-read-only (get-location-info (location (string-ascii 64)))
  (map-get? location-info location)
)

;; Get oracle count
(define-read-only (get-oracle-count)
  (ok (var-get oracle-count))
)

;; Check if location is registered
(define-read-only (is-location-registered (location (string-ascii 64)))
  (default-to false (map-get? location-registry location))
)

;; Get contract owner
(define-read-only (get-owner)
  (ok contract-owner)
)

;; Calculate average temperature for a location across multiple timestamps
(define-read-only (get-temperature-average 
  (location (string-ascii 64))
  (timestamp-1 uint)
  (timestamp-2 uint)
  (timestamp-3 uint)
)
  (let
    (
      (data-1 (map-get? weather-data { location: location, timestamp: timestamp-1 }))
      (data-2 (map-get? weather-data { location: location, timestamp: timestamp-2 }))
      (data-3 (map-get? weather-data { location: location, timestamp: timestamp-3 }))
    )
    (if (and (is-some data-1) (is-some data-2) (is-some data-3))
      (ok (/
        (+
          (get temperature (unwrap-panic data-1))
          (+ (get temperature (unwrap-panic data-2)) (get temperature (unwrap-panic data-3)))
        )
        3
      ))
      err-no-data
    )
  )
)

;; Get humidity reading
(define-read-only (get-humidity (location (string-ascii 64)) (timestamp uint))
  (match (map-get? weather-data { location: location, timestamp: timestamp })
    data (ok (get humidity data))
    err-no-data
  )
)

;; Get wind speed
(define-read-only (get-wind-speed (location (string-ascii 64)) (timestamp uint))
  (match (map-get? weather-data { location: location, timestamp: timestamp })
    data (ok (get wind-speed data))
    err-no-data
  )
)

;; Get solar radiation
(define-read-only (get-solar-radiation (location (string-ascii 64)) (timestamp uint))
  (match (map-get? weather-data { location: location, timestamp: timestamp })
    data (ok (get solar-radiation data))
    err-no-data
  )
)

;; Get LST reading
(define-read-only (get-lst-reading (location (string-ascii 64)) (timestamp uint))
  (match (map-get? weather-data { location: location, timestamp: timestamp })
    data (ok (get lst-reading data))
    err-no-data
  )
)

;; title: meteorology-oracle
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

