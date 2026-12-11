require "test_helper"

class NavigationTest < ActionDispatch::SystemTestCase
  driven_by :rack_test

  test "administrator can navigate to project registration and operations settings" do
    user = User.create!(email_address: "system-test@example.test", password: "system-passphrase", role: :admin)
    visit "/"
    assert_selector "h1", text: "ログイン"
    fill_in "メールアドレス", with: user.email_address
    fill_in "パスワード", with: "system-passphrase"
    click_button "ログイン"
    assert_selector "h1", text: "プロジェクト"
    click_link "プロジェクトを作成"
    assert_selector "h1", text: "プロジェクトを作成"
    click_link "管理"
    assert_selector "h1", text: "管理設定"
    assert_text "過去24時間の運用状況"
  end
end
