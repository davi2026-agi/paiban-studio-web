# Pro 用户系统部署说明（Supabase）

本项目继续使用 GitHub Pages 托管前端，不需要腾讯云或自购服务器。用户身份、账号资料和统计数据由 Supabase 免费套餐承载。

## 本阶段已准备
- 邮箱注册/登录所需的数据库结构
- 用户资料自动建档
- 登录记录 RPC（15 分钟去重）
- 排版/复制/导出使用事件
- 管理员专属统计 RPC
- 管理员用户列表 RPC
- 数据表开启 RLS，普通用户不能读取其他用户资料或管理员数据

## 你需要先做一次的设置
1. 打开 https://supabase.com/ ，注册并创建一个新项目。
2. 项目区域建议选离主要用户较近的区域；数据库密码自行保存，不要发给任何人。
3. 进入项目的 SQL Editor，打开本仓库的 `supabase/schema.sql`，复制全部内容并执行。
4. 在 Authentication -> URL Configuration 中，将 Site URL 设置为：
   `https://davi2026-agi.github.io`
   Redirect URLs 添加：
   `https://davi2026-agi.github.io/paiban-studio-web/**`
5. 在 Project Settings -> API 中找到 Project URL 和 anon/public key。它们可以用于浏览器前端；**不要分享 service_role key，也不要把它写进网页。**

## 管理员初始化
1. 先在排版助手的注册页注册你自己的邮箱。
2. 回到 Supabase -> SQL Editor，把 schema.sql 最后的管理员初始化 SQL 取消注释，并把邮箱替换为你的注册邮箱后执行。
3. 管理后台会通过数据库权限确认管理员身份；不能通过网页端自行把普通账号提升为管理员。

## 安全说明
- 数据库密码、service_role key、GitHub Token、邮箱验证码都不要发给我。
- 前端只使用 Supabase Project URL 和 anon/public key；安全边界由 RLS 与数据库函数控制。
- 目前统计范围是注册用户、近 7 天活跃用户、登录次数、使用事件；后续可扩展会员套餐、订阅和付费订单。
