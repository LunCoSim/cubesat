package CubeSat {
    private import ScalarValues::*;

    attribute def SourceLocator :> String;
    enum def EvidenceSourceRole { Reference; StudyAssumption; }
    part def EvidenceSource {
        attribute role : EvidenceSourceRole;
        attribute locator : SourceLocator;
    }
    part def RequirementEvidence {
        ref targetRequirement : SysML::RequirementUsage;
        ref part sources : EvidenceSource[0..*];
    }

    // Structure: one part per subsystem model in sim/models, wired in
    // sim/scenes/cubesat_leo.usda.
    port def PowerPort { out attribute powerW : Real; }
    port def DataPort { out attribute rateMbitS : Real; }

    part def OrbitDesign {
        doc /* Sun-synchronous circular orbit. Elements at epoch JD 2461396.0 TDB (21 Dec 2026, 12:00 TDB), chosen for a 10:30 descending node with an eclipse on every orbit. See BRIEF.md. */
        attribute semiMajorAxisKm : Real = 6928.137;
        attribute inclinationDeg : Real = 97.6;
        attribute raanDeg : Real = 67.5;
        attribute epochJdTdb : Real = 2461396.0;
    }
    part def AttitudeControl { port supply : ~PowerPort; }
    part def Thermal { port heaterSupply : ~PowerPort; }
    part def Payload { port supply : ~PowerPort; port images : DataPort; }
    part def Radio { port supply : ~PowerPort; port images : ~DataPort; port downlink : DataPort; }
    part def PowerSystem {
        port attitudeSupply : PowerPort;
        port heaterSupply : PowerPort;
        port payloadSupply : PowerPort;
        port radioSupply : PowerPort;
    }
    part def GroundStation { port downlink : ~DataPort; }

    part def Spacecraft {
        part power : PowerSystem;
        part attitude : AttitudeControl;
        part thermal : Thermal;
        part payload : Payload;
        part radio : Radio;
        connect power.attitudeSupply to attitude.supply;
        connect power.heaterSupply to thermal.heaterSupply;
        connect power.payloadSupply to payload.supply;
        connect power.radioSupply to radio.supply;
        connect payload.images to radio.images;
    }
    part def Mission {
        part orbit : OrbitDesign;
        part spacecraft : Spacecraft;
        part svalbard : GroundStation;
        part troll : GroundStation;
        part inuvik : GroundStation;
    }
    part mission : Mission;

    constraint def NoFailedChecks { in failedChecks : Integer; failedChecks == 0 }
    constraint def LocalTimeHeld { in ltdnH : Real; ltdnH >= 10.25 and ltdnH <= 10.75; }
    constraint def LifetimeReached { in lifetimeYears : Real; lifetimeYears >= 3.0; }
    constraint def PointingHeld { in errorDeg : Real; errorDeg >= 0.0 and errorDeg <= 1.0; }
    constraint def MomentumMargin { in momentumPercent : Real; momentumPercent >= 0.0 and momentumPercent <= 80.0; }
    constraint def BatteryAboveReserve { in lowestPercent : Real; lowestPercent >= 20.0 and lowestPercent <= 100.0; }
    constraint def EnergyRecovered { in finalPercent : Real; finalPercent >= 80.0 and finalPercent <= 100.0; }
    constraint def BatteryTemperatureSafe { in coldestDegC : Real; in warmestDegC : Real; coldestDegC >= 0.0 and warmestDegC <= 45.0; }
    constraint def PassesPerDay { in passes : Integer; passes >= 8; }
    constraint def DownlinkMargin { in capacityMBDay : Real; in madeMBDay : Real; madeMBDay > 0.0 and capacityMBDay > madeMBDay; }
    constraint def NothingLost { in lostMB : Real; lostMB >= 0.0 and lostMB <= 0.5; }
    constraint def StoreBounded { in storagePercent : Real; storagePercent >= 0.0 and storagePercent <= 100.1; }
    constraint def StoreEmptied { in highestDailyLowMB : Real; highestDailyLowMB >= 0.0 and highestDailyLowMB <= 100.0; }

    requirement def LocalTime {
        doc /* Over one day the orbit's descending node shall stay between 10:15 and 10:45 mean local solar time. Rationale: the same lighting in every photo. Verification: test, one simulated day. */
        require LocalTimeHeld;
    }
    requirement def Lifetime {
        doc /* At mean solar activity the orbit shall last at least 3 years without propulsion. Rationale: mission duration. Verification: analysis from the simulated drag decay. */
        require LifetimeReached;
    }
    requirement def NadirPointing {
        doc /* While pointing to Earth, from one hour after the start, the camera axis shall stay within 1 degree of nadir. Rationale: the photographed area is the planned one. Verification: test, largest error over one day. */
        require PointingHeld;
    }
    requirement def WheelMargin {
        doc /* The momentum stored in the reaction wheels shall not exceed 80 percent of their capacity. Rationale: control torque stays available. Verification: test, largest value over one day. */
        require MomentumMargin;
    }
    requirement def BatteryReserve {
        doc /* The battery charge shall never fall below 20 percent, at any photo interval from 5 s to 30 s. Rationale: safe-mode reserve. Verification: test, lowest value over the run. */
        require BatteryAboveReserve;
    }
    requirement def EnergyBalance {
        doc /* With one photo every 30 s, the battery shall hold at least 80 percent after one day. Rationale: the solar array covers every load. Verification: test. */
        require EnergyRecovered;
    }
    requirement def BatteryTemperature {
        doc /* The battery temperature shall stay between 0 and 45 degrees Celsius. Rationale: lithium-ion charging limits. Verification: test, extremes over one day. */
        require BatteryTemperatureSafe;
    }
    requirement def GroundContacts {
        doc /* Each ground station shall see the CubeSat above 5 degrees elevation on at least 8 passes a day. Rationale: regular commanding and downlink. Verification: test, passes counted over one day. */
        require PassesPerDay;
    }
    requirement def DownlinkCapacity {
        doc /* With one photo every 30 s, the three stations shall be able to receive more data in a day than the payload makes. Rationale: the backlog does not grow. Verification: test. */
        require DownlinkMargin;
    }
    requirement def DataKept {
        doc /* With one photo every 30 s, no more than 0.5 MB of photos shall be lost to a full store in a day. Verification: test. */
        require NothingLost;
    }
    requirement def StorageLimit {
        doc /* With one photo every 5 s, more than the stations can receive, the stored data shall stay within the 8 GB store. Rationale: overload is handled by dropping photos, not by corrupting the store. Verification: test. */
        require StoreBounded;
    }
    requirement def StoreEmptiesDaily {
        doc /* With one photo every 25 s, the store shall drop below 100 MB on every day. Rationale: a store that empties a little less each day loses photos only after weeks, which a one-day test misses. Verification: test over four days. */
        require StoreEmptied;
    }

    requirement def ModelsAtEveryRate {
        doc /* Every model of the twin shall keep running, and the CubeSat shall fly its orbit at the pace of the sky clock, at each time rate from 1x to 100 000x. In Earth pointing the camera shall stay on Earth at each of them, and turn by less than 0.1 deg when the panel's speed buttons change the rate. Rationale: the audience changes the rate freely. Verification: test, judged by its own checks. */
        require NoFailedChecks;
    }
    requirement def BudgetsAtEveryRate {
        doc /* The energy, heat, photos and data of an orbit shall not depend on the time rate it is flown at, up to 34 000x, within what one step can resolve. Rationale: the mission is studied at high rates and must be the same mission. Verification: test, whole orbits at each rate compared with the slowest one. */
        require NoFailedChecks;
    }
    requirement def LessonFollowsLearner {
        doc /* Each step of the first lesson shall complete only when the learner has acted or the models show the event it names. Rationale: the lesson teaches cause and effect. Verification: test, judged by its own checks. */
        require NoFailedChecks;
    }

    requirement def LinksShown {
        doc /* The CubeSat shall be drawn where the orbit model has it, and a link to a ground station shall be up only while the CubeSat stands above 5 degrees elevation there. Rationale: the picture teaches what the models compute. Verification: test against geometry worked out independently. */
        require NoFailedChecks;
    }

    requirement def MomentumKept {
        doc /* Bearing friction shall only pass momentum between the reaction wheels and the body; only the magnetorquers and outside torques shall change the total. Rationale: otherwise the magnetorquers look better than they are. Verification: test of the attitude model alone, against the exact decay. */
        require NoFailedChecks;
    }

    requirement def OrbitMatchesGmat {
        doc /* The orbit flown shall agree with the same orbit from NASA's GMAT for seven days: within 1 m without J2, and within 10 km plus 4 km a day with it. Passes and Earth's shadow shall start and end within 30 s and 15 s of GMAT's. Rationale: an orbit tool made by others finds mistakes that our own formulas share. Verification: test against saved GMAT results. */
        require NoFailedChecks;
    }

    requirement <'CS-001'> localTime : LocalTime { subject design : Mission; }
    requirement <'CS-002'> lifetime : Lifetime { subject design : Mission; }
    requirement <'CS-003'> nadirPointing : NadirPointing { subject design : Mission; }
    requirement <'CS-004'> wheelMargin : WheelMargin { subject design : Mission; }
    requirement <'CS-005'> batteryReserve : BatteryReserve { subject design : Mission; }
    requirement <'CS-006'> energyBalance : EnergyBalance { subject design : Mission; }
    requirement <'CS-007'> batteryTemperature : BatteryTemperature { subject design : Mission; }
    requirement <'CS-008'> groundContacts : GroundContacts { subject design : Mission; }
    requirement <'CS-009'> downlinkCapacity : DownlinkCapacity { subject design : Mission; }
    requirement <'CS-010'> dataKept : DataKept { subject design : Mission; }
    requirement <'CS-011'> storageLimit : StorageLimit { subject design : Mission; }
    requirement <'CS-012'> modelsAtEveryRate : ModelsAtEveryRate { subject design : Mission; }
    requirement <'CS-013'> lessonFollowsLearner : LessonFollowsLearner { subject design : Mission; }
    requirement <'CS-014'> linksShown : LinksShown { subject design : Mission; }
    requirement <'CS-015'> momentumKept : MomentumKept { subject design : Mission; }
    requirement <'CS-016'> budgetsAtEveryRate : BudgetsAtEveryRate { subject design : Mission; }
    requirement <'CS-017'> orbitMatchesGmat : OrbitMatchesGmat { subject design : Mission; }
    requirement <'CS-018'> storeEmptiesDaily : StoreEmptiesDaily { subject design : Mission; }

    satisfy localTime by mission;
    satisfy lifetime by mission;
    satisfy nadirPointing by mission;
    satisfy wheelMargin by mission;
    satisfy batteryReserve by mission;
    satisfy energyBalance by mission;
    satisfy batteryTemperature by mission;
    satisfy groundContacts by mission;
    satisfy downlinkCapacity by mission;
    satisfy dataKept by mission;
    satisfy storageLimit by mission;
    satisfy modelsAtEveryRate by mission;
    satisfy lessonFollowsLearner by mission;
    satisfy linksShown by mission;
    satisfy momentumKept by mission;
    satisfy budgetsAtEveryRate by mission;
    satisfy orbitMatchesGmat by mission;
    satisfy storeEmptiesDaily by mission;

    verification def MissionMatchesDesign {
        subject design : Mission;
        objective {
            verify localTime;
            verify lifetime;
            verify nadirPointing;
            verify wheelMargin;
            verify batteryReserve;
            verify energyBalance;
            verify batteryTemperature;
            verify groundContacts;
            verify downlinkCapacity;
            verify dataKept;
        }
    }
    verification def LimitsShowUp {
        subject design : Mission;
        objective {
            verify batteryReserve;
            verify storageLimit;
        }
    }
    verification def TimeRates {
        subject design : Mission;
        objective { verify modelsAtEveryRate; }
    }
    verification def RatesAgree {
        subject design : Mission;
        objective { verify budgetsAtEveryRate; }
    }
    verification def FirstOrbitLesson {
        subject design : Mission;
        objective { verify lessonFollowsLearner; }
    }
    verification def GroundLinks {
        subject design : Mission;
        objective { verify linksShown; }
    }
    verification def WheelsKeepMomentum {
        subject design : Mission;
        objective { verify momentumKept; }
    }
    verification def OrbitMatchesGmat {
        subject design : Mission;
        objective { verify orbitMatchesGmat; }
    }
    verification def TwoBodyMatchesGmat {
        subject design : Mission;
        objective { verify orbitMatchesGmat; }
    }
    verification def StoreEmpties {
        subject design : Mission;
        objective { verify storeEmptiesDaily; }
    }

    // The limits are this study's own design choices, explained in BRIEF.md.
    part study : EvidenceSource {
        attribute role : EvidenceSourceRole = "StudyAssumption";
        attribute locator : SourceLocator = "../BRIEF.md";
    }
    part evidenceLocalTime : RequirementEvidence { ref targetRequirement = localTime; ref sources = (study); }
    part evidenceLifetime : RequirementEvidence { ref targetRequirement = lifetime; ref sources = (study); }
    part evidenceNadirPointing : RequirementEvidence { ref targetRequirement = nadirPointing; ref sources = (study); }
    part evidenceWheelMargin : RequirementEvidence { ref targetRequirement = wheelMargin; ref sources = (study); }
    part evidenceBatteryReserve : RequirementEvidence { ref targetRequirement = batteryReserve; ref sources = (study); }
    part evidenceEnergyBalance : RequirementEvidence { ref targetRequirement = energyBalance; ref sources = (study); }
    part evidenceBatteryTemperature : RequirementEvidence { ref targetRequirement = batteryTemperature; ref sources = (study); }
    part evidenceGroundContacts : RequirementEvidence { ref targetRequirement = groundContacts; ref sources = (study); }
    part evidenceDownlinkCapacity : RequirementEvidence { ref targetRequirement = downlinkCapacity; ref sources = (study); }
    part evidenceDataKept : RequirementEvidence { ref targetRequirement = dataKept; ref sources = (study); }
    part evidenceStorageLimit : RequirementEvidence { ref targetRequirement = storageLimit; ref sources = (study); }
    part evidenceStoreEmptiesDaily : RequirementEvidence { ref targetRequirement = storeEmptiesDaily; ref sources = (study); }
    part evidenceModelsAtEveryRate : RequirementEvidence { ref targetRequirement = modelsAtEveryRate; ref sources = (study); }
    part evidenceLessonFollowsLearner : RequirementEvidence { ref targetRequirement = lessonFollowsLearner; ref sources = (study); }
    part evidenceBudgetsAtEveryRate : RequirementEvidence { ref targetRequirement = budgetsAtEveryRate; ref sources = (study); }
    part evidenceLinksShown : RequirementEvidence { ref targetRequirement = linksShown; ref sources = (study); }
    part evidenceOrbitMatchesGmat : RequirementEvidence { ref targetRequirement = orbitMatchesGmat; ref sources = (study); }
}
