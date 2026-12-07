(function () {
  var $ = function (s) { return document.querySelector(s); };
  function toast(t) {
    var m = $("#msg"); m.textContent = t; m.classList.add("show");
    setTimeout(function () { m.classList.remove("show"); }, 1800);
  }
  function post(url, body) {
    return fetch(url, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body || {})
    }).then(function (r) { return r.json(); });
  }
  function renderUsers(s) {
    var tb = $("#users"); tb.innerHTML = "";
    s.users.forEach(function (u) {
      var tr = document.createElement("tr");
      var td1 = document.createElement("td"); td1.textContent = u.user;
      var td2 = document.createElement("td");
      var pill = document.createElement("span");
      pill.className = "pill" + (u.role === "admin" ? " on" : "");
      pill.textContent = u.role; td2.appendChild(pill);
      var td3 = document.createElement("td");
      td3.textContent = new Date(u.created).toLocaleDateString();
      var td4 = document.createElement("td");
      if (u.user !== s.user) {
        var b = document.createElement("button");
        b.className = "danger"; b.textContent = "删除";
        b.onclick = function () {
          post("/admin/api/user/delete", { user: u.user }).then(function () {
            toast("已删除"); load();
          });
        };
        td4.appendChild(b);
      }
      tr.appendChild(td1); tr.appendChild(td2); tr.appendChild(td3); tr.appendChild(td4);
      tb.appendChild(tr);
    });
  }
  function load() {
    fetch("/admin/api/state").then(function (r) { return r.json(); }).then(function (s) {
      $("#who").textContent = s.user + " · " + (s.role || "user");
      document.querySelectorAll("[data-k]").forEach(function (el) {
        el.checked = !!s.state[el.dataset.k];
      });
      document.querySelectorAll("[data-n]").forEach(function (el) {
        el.value = s.state[el.dataset.n];
      });
      renderUsers(s);
    });
  }
  document.querySelectorAll("[data-k]").forEach(function (el) {
    el.onchange = function () {
      var o = {}; o[el.dataset.k] = el.checked;
      post("/admin/api/state", o).then(function () { toast("已保存"); });
    };
  });
  document.querySelectorAll("[data-n]").forEach(function (el) {
    el.onchange = function () {
      var o = {}; o[el.dataset.n] = Number(el.value);
      post("/admin/api/state", o).then(function () { toast("已保存"); });
    };
  });
  $("#add").onclick = function () {
    post("/admin/api/user", { user: $("#nu").value.trim(), pass: $("#np").value })
      .then(function (j) {
        toast(j.ok ? "已添加" : (j.error || "失败"));
        if (j.ok) { $("#nu").value = ""; $("#np").value = ""; load(); }
      });
  };
  $("#reap").onclick = function () {
    post("/admin/api/reap").then(function (j) {
      toast("清理：" + j.killedSessions + " 会话 / " + j.killedDirs + " 目录 / " + j.killedUsers + " 账号");
    });
  };
  $("#logout").onclick = function () {
    post("/admin/api/logout").then(function () { location.href = "/login"; });
  };
  load();
})();