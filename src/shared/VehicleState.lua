-- Shared state between VehicleService (the writer) and GarageService (the reader), so neither
-- requires the other. Server-side only.

local VehicleState = {}

VehicleState.live = {} -- [vehicleId] = the car's model in Workspace
VehicleState.drivers = {} -- [vehicleId] = the Player driving it, if any

return VehicleState
