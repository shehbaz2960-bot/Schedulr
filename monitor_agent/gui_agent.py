"""Schedulr Windows Agent GUI.

A compact desktop console for the existing read-only monitoring collector and
Supabase pairing/publishing client. The GUI is intentionally self-contained and
uses only Tkinter/ttk so it can be packaged with PyInstaller.
"""
import json
import os
from pathlib import Path
import queue
import sys
import threading
import tkinter as tk
from tkinter import messagebox, ttk
import time
from datetime import datetime
from urllib.error import URLError

from agent import Collector
from cloud_agent import (
    ApiError,
    Client,
    load_config,
    normalize_pairing_code,
    validate_pair,
    vault,
)

SERVICE_NAME = "Schedulr Monitoring Agent"
APP_TITLE = "Schedulr Windows Agent"

# Dark desktop palette shared with the Schedulr web application.
BG = "#0A0F1B"
PANEL = "#111B2B"
PANEL_ALT = "#162338"
FIELD = "#0D1727"
BORDER = "#293950"
TEXT = "#EAF0FA"
MUTED = "#91A0B6"
ACCENT = "#8B7CFF"
CYAN = "#35C7F4"
GREEN = "#31C48D"
AMBER = "#F4B860"
RED = "#F16D83"


def get_config_path():
    """Find config beside the packaged EXE, or at the repository root in dev."""
    if getattr(sys, "frozen", False):
        return Path(sys.executable).resolve().parent / "supabase.config.json"
    return Path(__file__).resolve().parent.parent / "supabase.config.json"


def get_saved_pair(project_url):
    raw = vault().get_password(SERVICE_NAME, project_url)
    if not raw:
        return None
    return validate_pair(json.loads(raw))


def format_rate(value):
    if value is None:
        return "—"
    value = float(value)
    if value >= 1024 * 1024:
        return f"{value / (1024 * 1024):.1f} MiB/s"
    if value >= 1024:
        return f"{value / 1024:.1f} KiB/s"
    return f"{value:.0f} B/s"


class SchedulrAgentWindow:
    def __init__(self, root):
        self.root = root
        self.root.title(APP_TITLE)
        self.root.geometry("1020x850")
        self.root.minsize(860, 720)
        self.root.configure(bg=BG)

        self.events = queue.Queue()
        self.stop_event = threading.Event()
        self.monitor_thread = None
        self.pair_thread = None
        self.is_pairing = False
        self.is_monitoring = False
        self.config_path = get_config_path()
        self.project_url = None
        self.paired = False

        self.status_var = tk.StringVar(value="Checking configuration...")
        self.config_var = tk.StringVar(value="")
        self.last_sync_var = tk.StringVar(value="Last successful upload: —")
        self.consent_var = tk.BooleanVar(value=False)
        self.share_process_var = tk.BooleanVar(value=False)
        self.interval_var = tk.StringVar(value="5")
        self.metric_vars = {
            "CPU": tk.StringVar(value="—"),
            "Memory": tk.StringVar(value="—"),
            "Disk": tk.StringVar(value="—"),
            "Network": tk.StringVar(value="—"),
        }

        self._configure_styles()
        self._build()
        self.status_var.trace_add("write", self._status_changed)
        self._refresh_pair_status()
        self.root.protocol("WM_DELETE_WINDOW", self.close)
        self.root.after(150, self._process_events)

    def _configure_styles(self):
        style = ttk.Style()
        try:
            style.theme_use("clam")
        except tk.TclError:
            pass

        style.configure(".", background=BG, foreground=TEXT, font=("Segoe UI", 10))
        style.configure("TFrame", background=BG)
        style.configure("TLabel", background=BG, foreground=TEXT)
        style.configure(
            "Muted.TLabel", background=BG, foreground=MUTED,
            font=("Segoe UI", 9),
        )
        style.configure(
            "Panel.TLabelframe", background=PANEL, bordercolor=BORDER,
            relief="solid", borderwidth=1,
        )
        style.configure(
            "Panel.TLabelframe.Label", background=PANEL, foreground=TEXT,
            font=("Segoe UI", 10, "bold"),
        )
        style.configure(
            "TEntry", fieldbackground=FIELD, foreground=TEXT,
            insertcolor=TEXT, bordercolor=BORDER, lightcolor=BORDER,
            darkcolor=BORDER, padding=(10, 8),
        )
        style.configure(
            "TCombobox", fieldbackground=FIELD, foreground=TEXT,
            background=PANEL_ALT, arrowcolor=TEXT, bordercolor=BORDER,
            padding=(8, 6),
        )
        style.map(
            "TCombobox",
            fieldbackground=[("readonly", FIELD)],
            foreground=[("readonly", TEXT)],
        )
        style.configure(
            "Accent.TButton", background=ACCENT, foreground="#FFFFFF",
            bordercolor=ACCENT, padding=(14, 9),
            font=("Segoe UI", 9, "bold"),
        )
        style.map(
            "Accent.TButton",
            background=[("active", "#7667E8"), ("disabled", "#3D3B62")],
            foreground=[("disabled", "#9AA0B4")],
        )
        style.configure(
            "Secondary.TButton", background=PANEL_ALT, foreground=TEXT,
            bordercolor=BORDER, padding=(12, 9),
            font=("Segoe UI", 9, "bold"),
        )
        style.map(
            "Secondary.TButton",
            background=[("active", "#20324D"), ("disabled", PANEL)],
        )
        style.configure(
            "TCheckbutton", background=PANEL, foreground=TEXT,
            font=("Segoe UI", 9),
        )
        style.map(
            "TCheckbutton",
            background=[("active", PANEL)],
            foreground=[("disabled", MUTED)],
        )
        style.configure(
            "Treeview", background=FIELD, fieldbackground=FIELD,
            foreground=TEXT, rowheight=29, bordercolor=BORDER,
            font=("Segoe UI", 9),
        )
        style.configure(
            "Treeview.Heading", background=PANEL_ALT, foreground=MUTED,
            relief="flat", font=("Segoe UI", 8, "bold"),
        )
        style.map(
            "Treeview",
            background=[("selected", "#34315F")],
            foreground=[("selected", "#FFFFFF")],
        )

    def _build(self):
        outer = tk.Frame(self.root, bg=BG, padx=22, pady=18)
        outer.pack(fill="both", expand=True)

        # Brand header
        header = tk.Frame(outer, bg=BG)
        header.pack(fill="x", pady=(0, 17))

        mark = tk.Label(
            header, text="S", bg=ACCENT, fg="#FFFFFF",
            font=("Segoe UI", 19, "bold"), width=2, height=1,
        )
        mark.pack(side="left", padx=(0, 13), ipady=4)

        title_box = tk.Frame(header, bg=BG)
        title_box.pack(side="left", fill="x", expand=True)
        tk.Label(
            title_box, text="Schedulr Windows Agent", bg=BG, fg=TEXT,
            font=("Segoe UI", 20, "bold"),
        ).pack(anchor="w")
        tk.Label(
            title_box,
            text="Live system telemetry · Secure device pairing · Read-only monitoring",
            bg=BG, fg=MUTED, font=("Segoe UI", 9),
        ).pack(anchor="w", pady=(3, 0))

        self.status_label = tk.Label(
            header, textvariable=self.status_var, bg="#172C2B", fg=GREEN,
            font=("Segoe UI", 9, "bold"), padx=13, pady=9,
        )
        self.status_label.pack(side="right", padx=(12, 0))

        # Live metric cards
        metrics = tk.Frame(outer, bg=BG)
        metrics.pack(fill="x", pady=(0, 14))
        for title, color, key in (
            ("CPU UTILIZATION", ACCENT, "CPU"),
            ("MEMORY", CYAN, "Memory"),
            ("DISK USAGE", GREEN, "Disk"),
            ("NETWORK", AMBER, "Network"),
        ):
            card = tk.Frame(
                metrics, bg=PANEL, highlightbackground=BORDER,
                highlightthickness=1, padx=15, pady=12,
            )
            card.pack(side="left", fill="both", expand=True, padx=(0, 9))
            tk.Label(
                card, text=title, bg=PANEL, fg=MUTED,
                font=("Segoe UI", 8, "bold"),
            ).pack(anchor="w")
            tk.Label(
                card, textvariable=self.metric_vars[key], bg=PANEL, fg=color,
                font=("Segoe UI", 18, "bold"),
            ).pack(anchor="w", pady=(5, 0))

        # Device pairing
        connection = ttk.LabelFrame(
            outer, text="  DEVICE CONNECTION  ", style="Panel.TLabelframe",
            padding=(15, 12),
        )
        connection.pack(fill="x", pady=(0, 12))

        ttk.Label(
            connection, textvariable=self.config_var, style="Muted.TLabel",
            wraplength=900,
        ).pack(anchor="w", pady=(0, 10))

        pair_row = ttk.Frame(connection)
        pair_row.pack(fill="x")
        ttk.Label(
            pair_row, text="One-time pairing code", width=22,
        ).pack(side="left")
        self.code_entry = ttk.Entry(pair_row, font=("Consolas", 12))
        self.code_entry.pack(side="left", fill="x", expand=True, padx=(0, 9))
        self.pair_button = ttk.Button(
            pair_row, text="Pair this PC", style="Accent.TButton",
            command=self.pair_device,
        )
        self.pair_button.pack(side="left")

        ttk.Checkbutton(
            connection,
            text=(
                "I own or am authorized to monitor this PC, and I consent "
                "to sending the selected telemetry to my Schedulr account."
            ),
            variable=self.consent_var,
        ).pack(anchor="w", pady=(10, 0))

        # Monitoring controls
        monitoring = ttk.LabelFrame(
            outer, text="  MONITORING CONTROLS  ", style="Panel.TLabelframe",
            padding=(15, 12),
        )
        monitoring.pack(fill="x", pady=(0, 12))

        control_row = ttk.Frame(monitoring)
        control_row.pack(fill="x")
        self.share_check = ttk.Checkbutton(
            control_row,
            text="Share process details with Task Monitor",
            variable=self.share_process_var,
        )
        self.share_check.pack(side="left")

        ttk.Label(
            control_row, text="Upload interval", style="Muted.TLabel",
        ).pack(side="left", padx=(24, 8))
        self.interval_box = ttk.Combobox(
            control_row, textvariable=self.interval_var,
            values=("5", "10", "15", "30", "60"),
            width=5, state="readonly",
        )
        self.interval_box.pack(side="left")
        ttk.Label(
            control_row, text="seconds", style="Muted.TLabel",
        ).pack(side="left", padx=(5, 0))

        ttk.Label(
            monitoring,
            text=(
                "When enabled, Task Monitor receives accessible process names, "
                "PIDs, start times, CPU, RAM and I/O rates. File paths, command "
                "lines and file contents are not collected."
            ),
            style="Muted.TLabel", wraplength=900,
        ).pack(anchor="w", pady=(7, 11))

        button_row = ttk.Frame(monitoring)
        button_row.pack(fill="x")
        self.start_button = ttk.Button(
            button_row, text="Start monitoring", style="Accent.TButton",
            command=self.start_monitoring,
        )
        self.start_button.pack(side="left")
        self.stop_button = ttk.Button(
            button_row, text="Stop monitoring", style="Secondary.TButton",
            command=self.stop_monitoring, state="disabled",
        )
        self.stop_button.pack(side="left", padx=(8, 0))
        ttk.Label(
            button_row, textvariable=self.last_sync_var,
            style="Muted.TLabel",
        ).pack(side="right")

        # Process activity and event log
        lower = tk.Frame(outer, bg=BG)
        lower.pack(fill="both", expand=True)

        process_panel = ttk.LabelFrame(
            lower, text="  TOP PROCESS ACTIVITY  ", style="Panel.TLabelframe",
            padding=(10, 9),
        )
        process_panel.pack(side="left", fill="both", expand=True, padx=(0, 7))
        self.process_tree = ttk.Treeview(
            process_panel,
            columns=("pid", "name", "cpu", "memory"),
            show="headings",
            height=8,
        )
        for column, label, width, anchor in (
            ("pid", "PID", 68, "center"),
            ("name", "PROCESS", 190, "w"),
            ("cpu", "CPU %", 76, "e"),
            ("memory", "RAM MiB", 86, "e"),
        ):
            self.process_tree.heading(column, text=label)
            self.process_tree.column(
                column, width=width, anchor=anchor,
                stretch=column == "name",
            )
        self.process_tree.pack(fill="both", expand=True)

        activity = ttk.LabelFrame(
            lower, text="  ACTIVITY LOG  ", style="Panel.TLabelframe",
            padding=(10, 9),
        )
        activity.pack(side="left", fill="both", expand=True, padx=(7, 0))
        log_frame = tk.Frame(activity, bg=FIELD)
        log_frame.pack(fill="both", expand=True)
        self.log_box = tk.Text(
            log_frame, height=9, wrap="word", state="disabled",
            font=("Consolas", 9), bg=FIELD, fg="#C8D4E6",
            insertbackground=TEXT, relief="flat", padx=10, pady=9,
            selectbackground="#34315F",
        )
        scrollbar = ttk.Scrollbar(
            log_frame, orient="vertical", command=self.log_box.yview,
        )
        self.log_box.configure(yscrollcommand=scrollbar.set)
        self.log_box.pack(side="left", fill="both", expand=True)
        scrollbar.pack(side="right", fill="y")
        self.log_box.tag_configure("success", foreground=GREEN)
        self.log_box.tag_configure("warning", foreground=AMBER)
        self.log_box.tag_configure("error", foreground=RED)
        self.log_box.tag_configure("muted", foreground=MUTED)

        tk.Label(
            outer,
            text="Read-only monitoring. Schedulr does not execute or terminate Windows processes.",
            bg=BG, fg=MUTED, font=("Segoe UI", 8),
        ).pack(anchor="w", pady=(11, 0))

    def _status_changed(self, *_):
        text = self.status_var.get().lower()
        if "active" in text or "paired" in text:
            foreground, background = GREEN, "#172C2B"
        elif "error" in text or "required" in text or "not paired" in text:
            foreground, background = RED, "#321F2A"
        else:
            foreground, background = AMBER, "#332B1D"
        if hasattr(self, "status_label"):
            self.status_label.configure(fg=foreground, bg=background)

    def _write_log(self, message):
        stamp = datetime.now().strftime("%H:%M:%S")
        lowered = message.lower()
        tag = (
            "error" if "failed" in lowered or "error" in lowered or "rejected" in lowered
            else "success" if "pass:" in lowered or "cloud sync ok" in lowered
            else "warning" if "retry" in lowered or "stopped" in lowered
            else "muted"
        )
        self.log_box.configure(state="normal")
        self.log_box.insert("end", f"[{stamp}] ", "muted")
        self.log_box.insert("end", f"{message}\n", tag)
        self.log_box.see("end")
        self.log_box.configure(state="disabled")

    def _update_live_view(self, snapshot):
        cpu = snapshot.get("cpu_percent")
        memory = snapshot.get("memory_percent")
        disk = snapshot.get("disk_percent")
        upload = snapshot.get("network_upload_bytes_per_sec")
        download = snapshot.get("network_download_bytes_per_sec")

        self.metric_vars["CPU"].set("—" if cpu is None else f"{cpu:.1f}%")
        self.metric_vars["Memory"].set("—" if memory is None else f"{memory:.1f}%")
        self.metric_vars["Disk"].set("—" if disk is None else f"{disk:.1f}%")
        self.metric_vars["Network"].set(
            f"↓ {format_rate(download)}  ↑ {format_rate(upload)}"
        )

        for item in self.process_tree.get_children():
            self.process_tree.delete(item)
        rows = snapshot.get("top_cpu", [])[:10]
        if not rows:
            note = (
                "No process readings yet"
                if self.share_process_var.get()
                else "Enable process sharing to show process details"
            )
            self.process_tree.insert("", "end", values=("—", note, "—", "—"))
        for process in rows:
            pid = process.get("pid", "—")
            name = str(process.get("name", "(unknown)"))[:34]
            process_cpu = process.get("cpu_percent")
            memory_bytes = process.get("memory_bytes")
            cpu_text = "—" if process_cpu is None else f"{process_cpu:.1f}"
            memory_text = (
                "—" if memory_bytes is None
                else f"{memory_bytes / (1024 * 1024):.1f}"
            )
            self.process_tree.insert(
                "", "end",
                values=(pid, name, cpu_text, memory_text),
            )

    def _refresh_pair_status(self):
        try:
            url, _ = load_config(self.config_path)
            self.project_url = url
            self.config_var.set("Project configuration: ready")
            self.paired = get_saved_pair(url) is not None
            if self.paired:
                self.status_var.set("Device paired · Monitoring stopped")
                self._write_log("This PC is already paired with your Schedulr account.")
            else:
                self.status_var.set("Device not paired")
                self._write_log("Generate a one-time code in Schedulr to pair this PC.")
        except FileNotFoundError:
            self.config_var.set(
                "Project configuration not found. The packaged app needs "
                "supabase.config.json beside the EXE."
            )
            self.status_var.set("Configuration required")
            self._write_log("The Supabase project configuration file is missing.")
        except Exception as exc:
            self.config_var.set("Project configuration could not be validated.")
            self.status_var.set("Configuration error")
            self._write_log(f"Configuration check failed ({type(exc).__name__}).")

        self.start_button.configure(
            state="normal" if self.paired else "disabled"
        )

    def pair_device(self):
        if self.is_pairing:
            return
        if not self.consent_var.get():
            messagebox.showwarning(
                APP_TITLE,
                "Please confirm that you own or are authorized to monitor this PC "
                "and consent to the selected telemetry.",
                parent=self.root,
            )
            return
        raw_code = self.code_entry.get().strip()
        try:
            pairing_code = normalize_pairing_code(raw_code)
        except ValueError as exc:
            messagebox.showerror(APP_TITLE, str(exc), parent=self.root)
            return

        if self.paired:
            proceed = messagebox.askyesno(
                APP_TITLE,
                "Pairing this PC will replace the currently paired computer "
                "for this Schedulr account. Continue?",
                parent=self.root,
            )
            if not proceed:
                return

        self.is_pairing = True
        self.pair_button.configure(state="disabled")
        self.status_var.set("Pairing this PC...")
        self._write_log("Sending one-time pairing request to Schedulr.")
        self.pair_thread = threading.Thread(
            target=self._pair_worker, args=(pairing_code,), daemon=True,
        )
        self.pair_thread.start()

    def _pair_worker(self, pairing_code):
        try:
            url, key = load_config(self.config_path)
            client = Client(url, key)
            paired_device = client.pair(pairing_code)
            vault().set_password(
                SERVICE_NAME, url, json.dumps(paired_device),
            )
            self.events.put(("paired", url))
        except ApiError as exc:
            if exc.status in (400, 401, 403, 404):
                message = (
                    "The pairing code was rejected or expired. "
                    "Generate a new code in Schedulr."
                )
            else:
                message = f"Pairing request failed ({exc}). Check the network and try again."
            self.events.put(("pair_error", message))
        except Exception as exc:
            self.events.put((
                "pair_error",
                f"Pairing could not be completed ({type(exc).__name__}). "
                "Check configuration and Windows Credential Manager.",
            ))

    def start_monitoring(self):
        if self.is_monitoring or (self.monitor_thread and self.monitor_thread.is_alive()):
            return
        if not self.paired:
            messagebox.showwarning(
                APP_TITLE, "Pair this PC with Schedulr before starting monitoring.",
                parent=self.root,
            )
            return

        interval = int(self.interval_var.get())
        include_catalog = self.share_process_var.get()
        self.stop_event.clear()
        self.start_button.configure(state="disabled")
        self.stop_button.configure(state="normal")
        self.pair_button.configure(state="disabled")
        self.share_check_state("disabled")
        self.interval_box.configure(state="disabled")
        self.status_var.set("Starting monitoring...")
        self.monitor_thread = threading.Thread(
            target=self._monitor_worker,
            args=(interval, include_catalog),
            daemon=True,
        )
        self.monitor_thread.start()

    def share_check_state(self, state):
        # Keep the process-sharing choice fixed for the lifetime of a session.
        self.share_check.configure(state=state)

    def _monitor_worker(self, interval, include_catalog):
        delay = interval
        try:
            url, key = load_config(self.config_path)
            raw = vault().get_password(SERVICE_NAME, url)
            if not raw:
                raise ValueError("No paired device credential was found.")
            pair = validate_pair(json.loads(raw))
            client = Client(url, key)
            collector = Collector(include_catalog=include_catalog)
            self.events.put(("monitor_started", include_catalog))

            while not self.stop_event.wait(delay):
                snapshot = collector.sample()
                try:
                    result = client.publish(pair, snapshot)
                    if not isinstance(result, dict) or result.get("accepted") is not True:
                        self.events.put((
                            "log",
                            "Schedulr did not accept the latest snapshot. Retrying shortly.",
                        ))
                        delay = min(60, delay * 2)
                    else:
                        self.events.put(("sync", snapshot))
                        delay = interval
                except ApiError as exc:
                    if exc.status in (400, 401, 403, 404) and exc.code != "429":
                        self.events.put((
                            "monitor_error",
                            f"Schedulr rejected the upload ({exc}). Check the device connection in Schedulr.",
                        ))
                        break
                    self.events.put(("log", f"Upload temporarily failed ({exc}); retrying."))
                    delay = min(60, delay * 2)
                except (URLError, TimeoutError, OSError):
                    self.events.put(("log", "Network unavailable; retrying with backoff."))
                    delay = min(60, delay * 2)
        except Exception as exc:
            self.events.put((
                "monitor_error",
                f"Monitoring could not start ({type(exc).__name__}). Check pairing and configuration.",
            ))
        finally:
            self.events.put(("monitor_stopped", None))

    def stop_monitoring(self):
        if self.monitor_thread and self.monitor_thread.is_alive():
            self.status_var.set("Stopping monitoring...")
            self.stop_button.configure(state="disabled")
            self.stop_event.set()

    def _process_events(self):
        try:
            while True:
                event, value = self.events.get_nowait()
                if event == "paired":
                    self.is_pairing = False
                    self.paired = True
                    self.project_url = value
                    self.code_entry.delete(0, "end")
                    self.status_var.set("Device paired · Monitoring stopped")
                    self.pair_button.configure(state="normal")
                    self.start_button.configure(state="normal")
                    self._write_log(
                        "PASS: This PC was paired. Its scoped credential is stored in Windows Credential Manager."
                    )
                elif event == "pair_error":
                    self.is_pairing = False
                    self.pair_button.configure(state="normal")
                    self.status_var.set(
                        "Device paired · Monitoring stopped"
                        if self.paired else "Device not paired"
                    )
                    self.start_button.configure(
                        state="normal" if self.paired else "disabled"
                    )
                    self._write_log(value)
                    messagebox.showerror(APP_TITLE, value, parent=self.root)
                elif event == "monitor_started":
                    self.is_monitoring = True
                    self.status_var.set("Monitoring · Cloud sync active")
                    self._write_log(
                        "Monitoring started. Task Monitor process sharing is "
                        + ("enabled." if value else "disabled.")
                    )
                elif event == "sync":
                    self._update_live_view(value)
                    self.last_sync_var.set(
                        "Last successful upload: "
                        + datetime.now().strftime("%Y-%m-%d %H:%M:%S")
                    )
                    self._write_log(
                        "CLOUD SYNC OK · "
                        f"CPU {value.get('cpu_percent', 0):.1f}% · "
                        f"RAM {value.get('memory_percent', 0):.1f}% · "
                        f"Disk {value.get('disk_percent', 0):.1f}% · "
                        f"{value.get('process_count', 0)} processes"
                    )
                elif event == "log":
                    self._write_log(value)
                elif event == "monitor_error":
                    self._write_log(value)
                    messagebox.showerror(APP_TITLE, value, parent=self.root)
                elif event == "monitor_stopped":
                    self.is_monitoring = False
                    self.stop_event.set()
                    self.status_var.set(
                        "Device paired · Monitoring stopped"
                        if self.paired else "Device not paired"
                    )
                    self.start_button.configure(
                        state="normal" if self.paired else "disabled"
                    )
                    self.stop_button.configure(state="disabled")
                    self.pair_button.configure(state="normal")
                    self.share_check_state("normal")
                    self.interval_box.configure(state="readonly")
                    self._write_log("Monitoring stopped.")
        except queue.Empty:
            pass
        if self.root.winfo_exists():
            self.root.after(250, self._process_events)

    def close(self):
        self.stop_event.set()
        self.root.destroy()


def main():
    if os.name != "nt":
        print("Schedulr Windows Agent can only run on Windows.")
        return 1
    root = tk.Tk()
    SchedulrAgentWindow(root)
    root.mainloop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
