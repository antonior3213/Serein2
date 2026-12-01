const api = globalThis.browser ?? globalThis.chrome;
const hostName = "com.serein.autofill";
const button = document.getElementById("fill");
const statusLine = document.getElementById("status");

button.addEventListener("click", () => {
  void startFill();
});

async function startFill() {
  button.disabled = true;
  statusLine.textContent = "Revisando el formulario…";
  try {
    const [tab] = await api.tabs.query({ active: true, lastFocusedWindow: true });
    if (!tab?.id || !/^https?:$/.test(new URL(tab.url ?? "").protocol)) {
      throw new Error("Abre primero una página web normal con el formulario.");
    }
    const token = crypto.randomUUID();
    const inspected = await api.scripting.executeScript({
      target: { tabId: tab.id },
      func: inspectForm,
      args: [token],
    });
    const form = inspected?.[0]?.result;
    if (!form || (!form.hasUsername && !form.hasPassword)) {
      throw new Error("No encuentro un campo de usuario o contraseña visible.");
    }

    statusLine.textContent = "Desbloquea Serein y elige la entrada.";
    const response = await sendNativeMessage({
      action: "fill",
      domain: form.domain,
      hasUsername: form.hasUsername,
      hasPassword: form.hasPassword,
    });
    if (!response?.ok) {
      statusLine.textContent = "No se completó el autocompletado.";
      button.disabled = false;
      return;
    }
    const filled = await api.scripting.executeScript({
      target: { tabId: tab.id },
      func: fillForm,
      args: [token, form.origin, response.username ?? null, response.password ?? null],
    });
    statusLine.textContent = filled?.[0]?.result > 0
      ? "Formulario completado."
      : "El formulario ha cambiado. Vuelve a seleccionar la entrada.";
  } catch (error) {
    statusLine.textContent = error instanceof Error
      ? error.message
      : "No se pudo conectar con Serein.";
  } finally {
    button.disabled = false;
  }
}

function sendNativeMessage(message) {
  if (globalThis.browser) {
    return api.runtime.sendNativeMessage(hostName, message);
  }
  return new Promise((resolve, reject) => {
    api.runtime.sendNativeMessage(hostName, message, (response) => {
      const error = api.runtime.lastError;
      if (error) reject(new Error("No se pudo conectar con Serein. Comprueba la instalación del conector local."));
      else resolve(response);
    });
  });
}

function inspectForm(token) {
  if (!/^https?:$/.test(location.protocol)) return null;
  const visible = (element) =>
    element instanceof HTMLInputElement &&
    !element.disabled &&
    !element.readOnly &&
    element.getClientRects().length > 0;
  const active = document.activeElement instanceof HTMLInputElement
    ? document.activeElement
    : null;
  const form = active?.form ?? document.querySelector("form") ?? document;
  const passwords = [...form.querySelectorAll('input[type="password"]')].filter(visible);
  const password = active?.type === "password" && visible(active)
    ? active
    : passwords[0];
  const usernameSelector = [
    'input[autocomplete="username"]',
    'input[type="email"]',
    'input[type="text"]',
    'input[type="tel"]',
  ].join(",");
  const usernames = [...form.querySelectorAll(usernameSelector)].filter(visible);
  const username = active && usernames.includes(active) ? active : usernames[0];
  if (!username && !password) return null;
  // Both injections run in the extension's isolated world for this document.
  globalThis.sereinPendingForm = { token, username, password, form };
  return {
    domain: location.hostname.toLowerCase(),
    origin: location.origin,
    hasUsername: !!username,
    hasPassword: !!password,
  };
}

function fillForm(token, origin, username, password) {
  const pending = globalThis.sereinPendingForm;
  if (!pending || pending.token !== token || location.origin !== origin) return 0;
  delete globalThis.sereinPendingForm;
  let count = 0;
  for (const [element, value, secret] of [
    [pending.username, username, false], [pending.password, password, true],
  ]) {
    if (value === null || !(element instanceof HTMLInputElement) ||
        element.ownerDocument !== document || !element.isConnected ||
        (element.form ?? document) !== pending.form || element.disabled ||
        element.readOnly || !element.getClientRects().length ||
        (element.type === "password") !== secret) continue;
    const setter = Object.getOwnPropertyDescriptor(
      HTMLInputElement.prototype,
      "value",
    )?.set;
    setter?.call(element, value);
    element.dispatchEvent(new Event("input", { bubbles: true }));
    element.dispatchEvent(new Event("change", { bubbles: true }));
    count++;
  }
  return count;
}
