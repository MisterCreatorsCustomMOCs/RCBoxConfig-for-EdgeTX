![RC Box Config](images/banner.png)

# RC Box Config

**Version 1.9** · EdgeTX Lua tool · made by **MisterCreators Custom MOCs** ([mistercreator.de](https://mistercreator.de))

RC Box Config sets up the **RC Box Mini 2.0** right from the transmitter. Every motor port gets
its own mode: normal, extra power for crawling, automatic stop at the end stop, or light output
with blink patterns. Ramps, start power, max power and brake are set per port as well.

The settings are sent to the box over the radio link and stored in the box. After that the box
works on its own, the tool is only needed to change something.

With telemetry you see the battery voltage and the current and power of every port live.

> Needs an **RC Box Mini 2.0** with firmware **0.3 or newer**.

![Main screen](images/main.png)

## Port modes

| Mode | What it does |
|------|--------------|
| **Normal** | Proportional, like the RC Box 1.0 |
| **Power** | More power under load at low speed, for crawling and heavy models. The box measures the motor every time it is switched on, so any LEGO motor works. |
| **End stop** | Stops the motor when the function is blocked (excavator arm, crane, tipper, linear actuator). It runs again in the opposite direction. Protects clutches and motors. |
| **Light** | For PF lights. Channel low = off, middle = on, high = pattern: steady, blinker, double flash or pulse. Brightness adjustable. |

For Normal, Power and End stop you can also set:

- **Start power** – the motor already moves at the smallest stick movement, no dead zone
- **Max power** – limits the port, e.g. for sensitive gearboxes
- **Ramp up / Ramp down** – smooth start and stop for scale models (0–5 s)
- **Neutral** – brake (the model holds on a slope) or coast

### End stop: set or teach

The stop current can be set in 0.01 A steps, separately for forward and reverse. Tap a value to type
it in on a keypad (works for every number in the tool). Or let the box learn it: tap **Teach**, choose
the speed (slower = gentler into the end stop) and tap **Start**. The box drives the port by itself,
2x forward and 2x back. Every time the function reaches its end, tap **End stop reached**.
The box measures the running current and the current at the end stop and calculates the limits.
Moving the stick of the port aborts.

The **start current is ignored**: the box only starts watching once the motor runs (at least
0.1 s after the start and the value below the limit for 60 ms), so a slow start doesn't count as an
end stop.

**Detection** (selectable per port):

| Detection | How it works |
|-----------|--------------|
| **Current** (default) | Stops when the motor current is above the limit |
| **Current + blocked** | Also stops when the motor is blocked at slow speed, where the current can't reach the limit any more (the box knows the motor resistance) |
| **Load** | Experimental: limit in % of the load (0 % = free running, 100 % = blocked) |

**PWM**: *Brake* (recommended: the box can calculate the motor current exactly, needed for *Load*) or *Coast* (like firmware 0.3; the motor current can't be measured exactly, false stops are possible).
After every stop the tool shows why the box stopped and the value, e.g. *Last stop: current 0.52 A*.

Small linear actuators with a slip clutch hardly draw more current at the end – the tool warns
you if the end stop is hard to detect. Requires box firmware 0.4 or newer.

<p>
  <img src="images/port.png" alt="Port settings" width="49%">
  <img src="images/light.png" alt="Light mode" width="49%">
</p>

## Widget "RC Box"

Shows the box on the main view: battery voltage, total power, mode and current of every
motor port, power of the servo header and of the external output, end stop / overload,
battery warning and failsafe. Display only.

![Widget](images/widget.png)

| Zone | Shows |
|------|-------|
| Full screen / 1 zone | Box with mode + current at every PF port, servo header with its power, list with bars + header / external power |
| Half / quarter | List P1–P4 with mode, current and bar + header / external power |
| Top bar / small | Voltage, power, 4 bars in the mode colours + header (green) and external (purple) |

Options: **MaxA** (current for a full bar, 0.1 A steps), **Watt** (power instead of current –
for the ports, servo header, external output and the total),
**View** (0 automatic, 1 always list, 2 always small).

## General settings

- **Battery type**: LiPo 2S/3S, Li-Ion 2S/3S or 6x AA
- **Soft undervoltage**: when the battery gets low, the box first reduces the power to 50 % and
  the LEDs blink, so you can still drive back. Then it switches off.
- **Measure R**: measure the motors of all power ports again
- **Factory reset**

![General settings](images/general.png)

## Sending the settings

Tap **Send** (one port) or **Send all**. The tool sends a short data packet on **CH14**
(about 2 s per port). The box knows these packets by a sequence that can't happen by hand
and checks every packet with a checksum, so nothing changes by accident.

- **AFHDS3 (with telemetry)**: the box acknowledges every packet, the tool shows it.
- **AFHDS2A (no telemetry)**: the channel LED of the port blinks 3 times on the box.

Limits, subtrim or reverse on CH14 don't matter. After sending, CH14 is free again.

![Sending](images/sending.png)

The settings are saved **for each model**, separately for the master box (CH1–8) and the
slave box (CH9–16).

## Telemetry

The box sends 10 sensors. Run **Telemetry > Discover new sensors** once. The tool finds them by
their type and order, the names don't matter. If you like, rename them:

| # | Sensor | Name |
|---|--------|------|
| 1 | Battery voltage | Batt |
| 2–5 | Current of port 1–4 | P1 … P4 |
| 6 | Current of the external supply (9V pin of the PF ports) | Ext |
| 7 | Current of the internal 5V (box + receiver) | BEC |
| 8 | Current of the servo header | Hdr |
| 9 | Box state (modes, acknowledge) | BxSt |
| 10 | Box info (end stop, overload, motor resistance) | BxIn |

## Install

Easiest: install **RC Box Config** in the **MC Functions Hub**.

By hand, copy to the SD card:

```
/SCRIPTS/TOOLS/RCBoxConfig.lua
/SCRIPTS/RCBoxConfig/rcboxmini.lua
/WIDGETS/RCBox/main.lua
```

Start the tool under **SYS > Tools > RC Box Config**. Add the widget **RC Box** to a screen
(long press on the main view > Screens > Setup widgets).

Made for color touch radios (480×320 like the Flysky Paladin PL18, also 480×272 like the TX16S).

---

© MisterCreators Custom MOCs · [mistercreator.de](https://mistercreator.de)
