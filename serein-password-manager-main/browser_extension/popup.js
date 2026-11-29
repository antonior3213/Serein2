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
    await api.scripting.executeScript({
      target: { tabId: tab.id },
      func: fillForm,
      args: [token, response.username ?? null, response.password ?? null],
    });
    statusLine.textContent = "Formulario completado.";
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
  document.querySelectorAll("[data-serein-autofill-token]").forEach((element) => {
    element.removeAttribute("data-serein-autofill-token");
    element.removeAttribute("data-serein-autofill-kind");
  });
  username?.setAttribute("data-serein-autofill-token", token);
  username?.setAttribute("data-serein-autofill-kind", "username");
  password?.setAttribute("data-serein-autofill-token", token);
  password?.setAttribute("data-serein-autofill-kind", "password");
  return {
    domain: location.hostname.toLowerCase(),
    hasUsername: !!username,
    hasPassword: !!password,
  };
}

function fillForm(token, username, password) {
  const targets = [...document.querySelectorAll("[data-serein-autofill-token]")]
    .filter((element) => element.getAttribute("data-serein-autofill-token") === token);
  let count = 0;
  for (const element of targets) {
    const kind = element.getAttribute("data-serein-autofill-kind");
    const value = kind === "username" ? username : password;
    if (value === null || !(element instanceof HTMLInputElement)) continue;
    const setter = Object.getOwnPropertyDescriptor(
      HTMLInputElement.prototype,
      "value",
    )?.set;
    setter?.call(element, value);
    element.dispatchEvent(new Event("input", { bubbles: true }));
    element.dispatchEvent(new Event("change", { bubbles: true }));
    element.removeAttribute("data-serein-autofill-token");
    element.removeAttribute("data-serein-autofill-kind");
    count++;
  }
  return count;
}
